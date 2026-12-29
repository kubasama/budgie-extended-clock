// SPDX-License-Identifier: GPL-2.0-or-later

/* Sun times from latitude/longitude using the standard sunrise equation
 * (about 1 minute accuracy at normal latitudes). */

namespace ExtendedClock {

    /* Whether the sun crosses a given altitude on a given day, or stays
     * above (POLAR_DAY) or below (POLAR_NIGHT) it all day. */
    public enum SunState { NORMAL, POLAR_DAY, POLAR_NIGHT }

    public enum Twilight {
        NONE, CIVIL, NAUTICAL, ASTRONOMICAL;

        public double altitude () {
            switch (this) {
            case CIVIL:        return -6.0;
            case NAUTICAL:     return -12.0;
            case ASTRONOMICAL: return -18.0;
            default:           return Sun.HORIZON;
            }
        }
    }

    /* Morning crossing (rise) and evening crossing (set) of one altitude */
    public class SunEvent {
        public SunState state = SunState.NORMAL;
        public DateTime? rise_time = null;
        public DateTime? set_time = null;
    }

    public class SunDay {
        public SunEvent sun;          /* sunrise / sunset */
        public SunEvent? twilight;    /* dawn / dusk, null when off */
        public SunEvent golden;       /* morning golden hour ends / evening one starts */
        public double day_hours;      /* sunrise → sunset, 0..24 */

        private static SunDay? cached = null;
        private static string cached_key = "";

        /* Same as compute (), but reuses the last result for the same day and place */
        public static SunDay for_day (DateTime local_day, double lat, double lon, Twilight tw) {
            var key = "%s %.5f %.5f %d".printf (local_day.format ("%F"), lat, lon, tw);
            if (cached == null || key != cached_key) {
                cached = compute (local_day, lat, lon, tw);
                cached_key = key;
            }
            return cached;
        }

        public static SunDay compute (DateTime local_day, double lat, double lon, Twilight tw) {
            var d = new SunDay ();
            d.sun = event_for (local_day, lat, lon, Sun.HORIZON);
            d.twilight = tw == Twilight.NONE ? null : event_for (local_day, lat, lon, tw.altitude ());
            d.golden = event_for (local_day, lat, lon, Sun.GOLDEN);
            switch (d.sun.state) {
            case SunState.POLAR_DAY:   d.day_hours = 24.0; break;
            case SunState.POLAR_NIGHT: d.day_hours = 0.0; break;
            default:
                d.day_hours = (d.sun.set_time.to_unix () - d.sun.rise_time.to_unix ()) / 3600.0;
                break;
            }
            return d;
        }

        /* lat: north positive, lon: east positive, altitude in degrees */
        public static SunEvent event_for (DateTime local_day, double lat, double lon, double altitude) {
            var res = new SunEvent ();

            /* Julian day at 12:00 UTC of the given calendar date */
            var noon_utc = new DateTime.utc (local_day.get_year (), local_day.get_month (),
                                             local_day.get_day_of_month (), 12, 0, 0);
            double n = Math.round (Sun.days_since_j2000 (noon_utc.to_unix ()));

            double j_star = n - lon / 360.0;
            double m = Sun.mod360 (357.5291 + 0.98560028 * j_star);
            double c = 1.9148 * Sun.sind (m) + 0.0200 * Sun.sind (2 * m) + 0.0003 * Sun.sind (3 * m);
            double lambda = Sun.mod360 (m + c + 180.0 + 102.9372);
            double j_transit = Sun.J2000 + j_star + 0.0053 * Sun.sind (m) - 0.0069 * Sun.sind (2 * lambda);
            double sin_d = Sun.sind (lambda) * Sun.sind (23.4397);
            double cos_d = Math.cos (Math.asin (sin_d));

            double cos_w = (Sun.sind (altitude) - Sun.sind (lat) * sin_d) / (Sun.cosd (lat) * cos_d);

            if (cos_w > 1.0) { res.state = SunState.POLAR_NIGHT; return res; }
            if (cos_w < -1.0) { res.state = SunState.POLAR_DAY; return res; }

            double w = Sun.deg (Math.acos (cos_w));
            res.rise_time = from_jd (j_transit - w / 360.0);
            res.set_time = from_jd (j_transit + w / 360.0);
            return res;
        }

        private static DateTime from_jd (double j) {
            int64 secs = (int64) Math.round ((j - Sun.UNIX_EPOCH_JD) * 86400.0);
            return new DateTime.from_unix_local (secs);
        }
    }

    namespace Sun {
        /* altitudes, degrees */
        public const double HORIZON = -0.833;   /* sunrise / sunset, refraction included */
        public const double GOLDEN = 6.0;       /* golden hour above the horizon */

        /* Julian days */
        internal const double UNIX_EPOCH_JD = 2440587.5;
        internal const double J2000 = 2451545.0;

        internal double rad (double d) { return d * Math.PI / 180.0; }
        internal double deg (double r) { return r * 180.0 / Math.PI; }
        internal double sind (double d) { return Math.sin (rad (d)); }
        internal double cosd (double d) { return Math.cos (rad (d)); }
        internal double mod360 (double x) {
            double r = Math.fmod (x, 360.0);
            return r < 0 ? r + 360.0 : r;
        }
        internal double days_since_j2000 (int64 t) { return t / 86400.0 + UNIX_EPOCH_JD - J2000; }

        /* The sun's height above the horizon in degrees at unix time `t`
         * (low-precision solar position, good to a fraction of a degree) */
        public double altitude (int64 t, double lat, double lon) {
            double n = days_since_j2000 (t);
            double l = Math.fmod (280.460 + 0.9856474 * n, 360);
            double g = rad (Math.fmod (357.528 + 0.9856003 * n, 360));
            double lambda = rad (l + 1.915 * Math.sin (g) + 0.020 * Math.sin (2 * g));
            double eps = rad (23.439 - 0.0000004 * n);
            double ra = Math.atan2 (Math.cos (eps) * Math.sin (lambda), Math.cos (lambda));
            double dec = Math.asin (Math.sin (eps) * Math.sin (lambda));
            double gmst = Math.fmod (18.697374558 + 24.06570982441908 * n, 24);
            double ha = rad (gmst * 15 + lon) - ra;
            double phi = rad (lat);
            return deg (Math.asin (Math.sin (phi) * Math.sin (dec) + Math.cos (phi) * Math.cos (dec) * Math.cos (ha)));
        }

        /* what the sky is doing at that altitude, for tooltips */
        public string phase (double alt) {
            if (alt >= GOLDEN) return _("Day");
            if (alt >= HORIZON) return _("Golden hour");
            if (alt >= Twilight.CIVIL.altitude ()) return _("Civil twilight");
            if (alt >= Twilight.NAUTICAL.altitude ()) return _("Nautical twilight");
            if (alt >= Twilight.ASTRONOMICAL.altitude ()) return _("Astronomical twilight");
            return _("Night");
        }
    }

    namespace Fmt {
        public string time (DateTime? t, bool use_24h, bool secs = false) {
            if (t == null) return "—";
            string f;
            if (use_24h) f = secs ? "%H:%M:%S" : "%H:%M";
            else f = secs ? "%l:%M:%S %p" : "%l:%M %p";
            return (t.format (f) ?? "").strip ();
        }

        /* noon on weekday `i` of some week, 0 = Monday … 6 = Sunday, for day names */
        public DateTime weekday (int i) {
            return new DateTime.local (2024, 1, 1, 12, 0, 0).add_days (i);   /* 1 Jan 2024 was a Monday */
        }

        /* "10 min", "1 h 30 min", "45 s" */
        public string duration (int seconds) {
            int h = seconds / 3600, m = (seconds % 3600) / 60, s = seconds % 60;
            string[] parts = {};
            if (h > 0) parts += _("%d h").printf (h);
            if (m > 0) parts += _("%d min").printf (m);
            if (s > 0 || parts.length == 0) parts += _("%d s").printf (s);
            return string.joinv (" ", parts);
        }

        /* "4:59", "1:04:59" */
        public string countdown (int64 seconds) {
            if (seconds < 0) seconds = 0;
            int64 h = seconds / 3600, m = (seconds % 3600) / 60, s = seconds % 60;
            return h > 0 ? "%lld:%02lld:%02lld".printf (h, m, s) : "%lld:%02lld".printf (m, s);
        }

        /* "4h 3m", "45m", "2d 3h", rounded up to the minute */
        public string short_span (int64 seconds) {
            int m = (int) ((seconds + 59) / 60), h = m / 60, d = h / 24;
            /* Translators: days and hours, as short as possible: "2d 3h" */
            if (d > 0) return _("%dd %dh").printf (d, h % 24);
            if (h > 0) return _("%dh %dm").printf (h, m % 60);
            return _("%dm").printf (m);
        }

        /* "6h", "5h 30m" */
        public string short_hm (int minutes) {
            int h = minutes / 60, m = minutes % 60;
            /* Translators: hours, as short as possible: "6h" */
            if (m == 0) return _("%dh").printf (h);
            /* Translators: hours and minutes, as short as possible: "5h 30m" */
            return _("%dh %dm").printf (h, m);
        }

        /* "Tuesday, 29 December", the way the language writes it */
        public string long_date (DateTime t) {
            /* Translators: a date without the year, in strftime codes: %A weekday,
             * %-d day, %B month. Put them in your language's order. */
            /* xgettext:no-c-format */
            return (t.format (_("%A, %-d %B")) ?? "").strip ();
        }

        public string hours (double h) {
            int mins = (int) Math.round (h * 60.0);
            return _("%d h %02d min").printf (mins / 60, mins % 60);
        }
    }
}
