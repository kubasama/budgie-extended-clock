// SPDX-License-Identifier: GPL-2.0-or-later

/* The sun over the hours around now. The strip is shaded by how high the sun
 * is (night, astronomical/nautical/civil twilight, golden hour, day) with its
 * path drawn over it and the horizon dashed. "Now" stays in the middle; the
 * day slides past it. Hour marks along the bottom. In the applet's menu and
 * in Raven, each with its own number of hours. */

namespace ExtendedClock {

    public class SunGraph : Gtk.Box {
        private Config cfg;
        private Gtk.DrawingArea area;
        private Gtk.Label hint;

        /* hours from edge to edge */
        public int hours { get; set; default = 24; }

        /* altitude (degrees) → colour, blended between neighbours */
        private struct Stop { double alt; double r; double g; double b; }
        private const Stop[] STOPS = {
            { -90,   0.04, 0.05, 0.13 },
            { -18,   0.06, 0.08, 0.20 },   /* astronomical night ends */
            { -12,   0.11, 0.14, 0.32 },   /* nautical */
            { -6,    0.24, 0.24, 0.48 },   /* civil */
            { -0.83, 0.55, 0.36, 0.55 },   /* sunrise/sunset */
            { 2,     0.94, 0.55, 0.30 },
            { 6,     0.97, 0.76, 0.36 },   /* golden hour ends */
            { 14,    0.55, 0.76, 0.96 },
            { 40,    0.36, 0.64, 0.95 },
            { 90,    0.30, 0.58, 0.93 },
        };

        private const int HEIGHT = 64;
        private const int TICKS = 16;          /* room for the hour labels */
        /* vertical range of the path: fitted to the hours shown, so the
         * curve fills the strip in winter and summer alike */
        private double alt_min = -30;
        private double alt_max = 70;

        /* hours_prop: the Config property with the hours to show;
         * no_place: what to say while no location is set */
        public SunGraph (string hours_prop, string no_place) {
            Object (orientation: Gtk.Orientation.VERTICAL, spacing: 0);
            cfg = Config.get_default ();
            cfg.bind_property (hours_prop, this, "hours", BindingFlags.SYNC_CREATE);

            area = new Gtk.DrawingArea ();
            area.set_size_request (-1, HEIGHT + TICKS);
            area.draw.connect (paint);
            area.has_tooltip = true;
            area.query_tooltip.connect (on_tooltip);
            pack_start (area, false, false, 0);

            hint = Ui.placeholder (no_place, 12);
            hint.no_show_all = true;
            pack_start (hint, false, false, 0);

            Ui.tie (this, cfg, cfg.changed.connect (refresh));
            /* slide along once a minute while open */
            Ui.tick_while_mapped (this, false, refresh);
            refresh ();
        }

        private void refresh () {
            bool has = cfg.has_location ();
            area.visible = has;
            hint.visible = !has;
            area.queue_draw ();
        }

        private static void colour_at (double alt, out double r, out double g, out double b) {
            for (int i = 1; i < STOPS.length; i++) {
                if (alt <= STOPS[i].alt) {
                    var a = STOPS[i - 1];
                    var z = STOPS[i];
                    double f = ((alt - a.alt) / (z.alt - a.alt)).clamp (0, 1);
                    r = a.r + (z.r - a.r) * f;
                    g = a.g + (z.g - a.g) * f;
                    b = a.b + (z.b - a.b) * f;
                    return;
                }
            }
            var last = STOPS[STOPS.length - 1];
            r = last.r; g = last.g; b = last.b;
        }

        private double span_seconds () { return hours.clamp (6, 72) * 3600.0; }

        /* x pixel → unix time, now in the middle */
        private int64 time_at (double x, int w, int64 now) {
            return now + (int64) ((x - w / 2.0) / w * span_seconds ());
        }

        private double y_of (double alt) {
            double f = (alt - alt_min) / (alt_max - alt_min);
            return 4 + (HEIGHT - 8) * (1 - f.clamp (0, 1));   /* 4 px clear top and bottom */
        }

        private bool paint (Cairo.Context cr) {
            int w = area.get_allocated_width ();
            int64 now = new DateTime.now_utc ().to_unix ();
            double lat = cfg.latitude, lon = cfg.longitude;

            /* rounded strip */
            double radius = 6;
            cr.save ();
            cr.new_sub_path ();
            cr.arc (w - radius, radius, radius, -Math.PI / 2, 0);
            cr.arc (w - radius, HEIGHT - radius, radius, 0, Math.PI / 2);
            cr.arc (radius, HEIGHT - radius, radius, Math.PI / 2, Math.PI);
            cr.arc (radius, radius, radius, Math.PI, 3 * Math.PI / 2);
            cr.close_path ();
            cr.clip ();

            /* shading, one column every 2 px; remember the path */
            double[] alts = new double[w / 2 + 2];
            for (int x = 0, i = 0; x <= w; x += 2, i++) {
                double alt = Sun.altitude (time_at (x, w, now), lat, lon);
                alts[i] = alt;
                double r, g, b;
                colour_at (alt, out r, out g, out b);
                cr.set_source_rgb (r, g, b);
                cr.rectangle (x, 0, 2, HEIGHT);
                cr.fill ();
            }

            alt_min = double.MAX;
            alt_max = -double.MAX;
            foreach (var a in alts) { alt_min = double.min (alt_min, a); alt_max = double.max (alt_max, a); }
            /* keep the horizon in view, with a little room around the curve */
            alt_min = double.min (alt_min, -5) - 3;
            alt_max = double.max (alt_max, 5) + 3;

            /* horizon */
            cr.set_source_rgba (1, 1, 1, 0.35);
            cr.set_line_width (1);
            cr.set_dash ({ 3, 3 }, 0);
            double hy = Math.round (y_of (0)) + 0.5;
            cr.move_to (0, hy);
            cr.line_to (w, hy);
            cr.stroke ();
            cr.set_dash (null, 0);

            /* the sun's path */
            cr.set_source_rgba (1, 1, 1, 0.85);
            cr.set_line_width (1.5);
            for (int x = 0, i = 0; x <= w; x += 2, i++) {
                if (x == 0) cr.move_to (x, y_of (alts[i])); else cr.line_to (x, y_of (alts[i]));
            }
            cr.stroke ();

            /* now: a line through the middle and the sun on its path */
            double mx = Math.round (w / 2.0) + 0.5;
            cr.set_source_rgba (1, 1, 1, 0.9);
            cr.set_line_width (1);
            cr.move_to (mx, 0);
            cr.line_to (mx, HEIGHT);
            cr.stroke ();
            double now_alt = Sun.altitude (now, lat, lon);
            double sy = y_of (now_alt);
            cr.arc (mx, sy, 4.5, 0, 2 * Math.PI);
            if (now_alt > Sun.HORIZON) cr.set_source_rgb (1.0, 0.85, 0.35);
            else cr.set_source_rgb (0.85, 0.88, 1.0);
            cr.fill_preserve ();
            cr.set_source_rgba (0, 0, 0, 0.5);
            cr.set_line_width (1);
            cr.stroke ();
            cr.restore ();

            /* hour marks under the strip, every 3 h (6 h when wide spans) */
            var fg = area.get_style_context ().get_color (area.get_state_flags ());
            int step_h = hours > 30 ? 6 : 3;
            int64 first = time_at (0, w, now);
            var local_first = new DateTime.from_unix_local (first);
            /* round up to the next whole step in local time */
            var t = new DateTime.local (local_first.get_year (), local_first.get_month (),
                                        local_first.get_day_of_month (), local_first.get_hour (), 0, 0).add_hours (1);
            while (t.get_hour () % step_h != 0) t = t.add_hours (1);
            var layout = area.create_pango_layout (null);
            layout.set_attributes (Layout.attrs (null, 0, 0.8));
            for (; t.to_unix () < time_at (w, w, now); t = t.add_hours (step_h)) {
                double x = (t.to_unix () - now) / span_seconds () * w + w / 2.0;
                cr.set_source_rgba (fg.red, fg.green, fg.blue, 0.35);
                cr.move_to (Math.round (x) + 0.5, HEIGHT);
                cr.line_to (Math.round (x) + 0.5, HEIGHT + 3);
                cr.stroke ();
                layout.set_text (cfg.use_24h ? t.format ("%H") ?? "" : (t.format ("%l%P") ?? "").strip (), -1);
                int lw, lh;
                layout.get_pixel_size (out lw, out lh);
                if (x - lw / 2.0 < 0 || x + lw / 2.0 > w) continue;
                cr.set_source_rgba (fg.red, fg.green, fg.blue, 0.55);
                cr.move_to (x - lw / 2.0, HEIGHT + 3);
                Pango.cairo_show_layout (cr, layout);
            }
            return false;
        }

        /* hovering shows the time there and what the sky is doing */
        private bool on_tooltip (int x, int y, bool keyboard, Gtk.Tooltip tip) {
            int w = area.get_allocated_width ();
            int64 t = time_at (x, w, new DateTime.now_utc ().to_unix ());
            double alt = Sun.altitude (t, cfg.latitude, cfg.longitude);
            var local = new DateTime.from_unix_local (t);
            /* Translators: weekday, time, what the sky is doing, the sun's height */
            tip.set_text (_("%s %s · %s (sun %+.0f°)").printf (local.format ("%a") ?? "",
                          Fmt.time (local, cfg.use_24h), Sun.phase (alt), alt));
            return true;
        }
    }
}
