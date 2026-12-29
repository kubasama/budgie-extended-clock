// SPDX-License-Identifier: GPL-2.0-or-later

/* Monitor names (shared so the clock and the panel agree on them) and
 * text sizes (shared so the position preview matches the real clock). */

namespace ExtendedClock {

    public class MonitorEntry {
        public string id;
        public Gdk.Monitor monitor;

        public MonitorEntry (string id, Gdk.Monitor monitor) {
            this.id = id;
            this.monitor = monitor;
        }

        public string describe () {
            var g = monitor.geometry;
            return (monitor.is_primary () ? _("%d×%d, primary") : "%d×%d").printf (g.width, g.height);
        }
    }

    namespace Monitors {
        /* Stable, human-readable id per monitor: "<maker> <model>", deduplicated.
         * Survives plugging the screen into a different port. */
        public GenericArray<MonitorEntry> scan (Gdk.Display display) {
            var list = new GenericArray<MonitorEntry> ();
            var seen = new GenericSet<string> (str_hash, str_equal);
            for (int i = 0; i < display.get_n_monitors (); i++) {
                var m = display.get_monitor (i);
                string[] parts = {};
                foreach (var part in new string?[] { m.manufacturer, m.model }) {
                    var p = (part ?? "").strip ();
                    if (p != "" && p.down () != "unknown") parts += p;
                }
                /* not translated: it names the monitor in config.ini */
                var id = parts.length > 0 ? string.joinv (" ", parts) : "Monitor %d".printf (i + 1);
                id = id.replace ("[", "(").replace ("]", ")");   /* keep INI group names sane */
                var unique = id;
                for (int n = 2; seen.contains (unique); n++) unique = "%s #%d".printf (id, n);
                seen.add (unique);
                list.add (new MonitorEntry (unique, m));
            }
            return list;
        }
    }

    /* Point sizes for one clock, after the monitor's scale */
    public struct Metrics {
        public double time_pt;
        public double date_pt;
        public double sun_pt;
        public int icon_px;

        public Metrics (Config cfg, MonitorConfig mc) {
            double k = mc.scale / 100.0;
            time_pt = Layout.font_pt (cfg.time_font, 56) * k;
            date_pt = Layout.font_pt (cfg.date_font, 18) * k;
            sun_pt = date_pt * 0.85;
            icon_px = Layout.icon_px (sun_pt);
        }
    }

    namespace Layout {
        public double font_pt (string font, double fallback) {
            return points (Pango.FontDescription.from_string (font), fallback);
        }

        public double points (Pango.FontDescription fd, double fallback) {
            return fd.get_size () > 0 ? fd.get_size () / (double) Pango.SCALE : fallback;
        }

        /* font at size_pt (0 = its own size), tabular digits, and `scale`
         * relative to the surrounding text */
        public Pango.AttrList attrs (string? font, double size_pt = 0, double scale = 1.0) {
            var a = new Pango.AttrList ();
            if (font != null) {
                var fd = Pango.FontDescription.from_string (font);
                if (size_pt > 0) fd.set_size ((int) (size_pt * Pango.SCALE));
                a.insert (new Pango.AttrFontDesc (fd));
            }
            /* tabular digits, so the clock doesn't wobble as the numbers change */
            a.insert (new Pango.AttrFontFeatures ("tnum"));
            if (scale != 1.0) a.insert (Pango.attr_scale_new (scale));
            return a;
        }

        public int icon_px (double text_pt) {
            return (int) Math.round (text_pt * 96.0 / 72.0 * 1.15);
        }

        private void measure (Pango.Context ctx, string text, Pango.AttrList a, ref int w, ref int h) {
            var layout = new Pango.Layout (ctx);
            layout.set_attributes (a);
            layout.set_text (text, -1);
            int lw, lh;
            layout.get_pixel_size (out lw, out lh);
            w = int.max (w, lw);
            h += lh;
        }

        /* Approximate on-screen size of the clock, for the position preview */
        public void estimate (Config cfg, MonitorConfig mc, Pango.Context ctx, out int width, out int height) {
            var m = Metrics (cfg, mc);
            int w = 0, h = 0;
            var now = new DateTime.now_local ();
            measure (ctx, Fmt.time (now, cfg.use_24h, cfg.show_seconds), attrs (cfg.time_font, m.time_pt), ref w, ref h);
            if (cfg.show_date)
                measure (ctx, cfg.date_text (now), attrs (cfg.date_font, m.date_pt), ref w, ref h);
            if (cfg.show_sun) {
                int rows = 1 + (cfg.twilight != Twilight.NONE ? 1 : 0)
                             + (cfg.show_golden_hour ? 1 : 0) + (cfg.show_day_length ? 1 : 0);
                int ip = m.icon_px;
                int rw = 0, rh = 0;
                measure (ctx, "00:00", attrs (cfg.date_font, m.sun_pt), ref rw, ref rh);
                w = int.max (w, 2 * (ip + rw) + (int) (ip * 1.2));
                h += rows * (int.max (ip, rh) + (int) (ip * 0.08));
            }
            width = int.max (w, 20);
            height = int.max (h, 20);
        }
    }
}
