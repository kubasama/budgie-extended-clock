// SPDX-License-Identifier: GPL-2.0-or-later

/* Clocks for other time zones, one line each:
 *
 *   Tokyo                         07:32
 *   Tomorrow · +8h
 *
 * The menu leaves this section out while no zones are set. */

namespace ExtendedClock {

    public class WorldClocks : Gtk.Box {
        private Config cfg;
        private Gtk.ListBox list;
        private string built_for = "\x01";

        private class Line {
            public WorldClock clock;
            public Gtk.Label time;
            public Gtk.Label sub;
        }
        private Line[] lines = {};

        public WorldClocks () {
            Object (orientation: Gtk.Orientation.VERTICAL, spacing: 0);
            cfg = Config.get_default ();
            list = new Gtk.ListBox ();
            list.selection_mode = Gtk.SelectionMode.NONE;
            Ui.transparent_list (list);
            pack_start (list, false, false, 0);

            Ui.tie (this, cfg, cfg.changed.connect (rebuild));
            Ui.tick_while_mapped (this, false, update);
            rebuild ();
        }

        private void rebuild () {
            if (cfg.world_clocks == built_for) { update (); return; }
            built_for = cfg.world_clocks;
            foreach (var c in list.get_children ()) c.destroy ();
            lines = {};

            foreach (var c in WorldClock.parse (built_for)) {
                var line = new Line ();
                line.clock = c;

                var box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 8);
                box.margin = 4;
                var text = new Gtk.Box (Gtk.Orientation.VERTICAL, 2);
                var name = new Gtk.Label (c.name);
                name.halign = Gtk.Align.START;
                name.ellipsize = Pango.EllipsizeMode.END;
                line.sub = Ui.dim_label (null);
                line.sub.halign = Gtk.Align.START;
                text.pack_start (name, false, false, 0);
                text.pack_start (line.sub, false, false, 0);
                box.pack_start (text, true, true, 0);

                line.time = new Gtk.Label (null);
                line.time.attributes = Layout.attrs (null, 0, 1.5);
                line.time.valign = Gtk.Align.CENTER;
                box.pack_end (line.time, false, false, 0);
                lines += line;

                var row = new Gtk.ListBoxRow ();
                row.activatable = false;
                row.tooltip_text = c.zone;
                row.add (box);
                list.add (row);
            }
            list.show_all ();
            update ();
        }

        private void update () {
            var now = new DateTime.now_local ();
            foreach (var line in lines) {
                var tz = line.clock.time_zone ();
                if (tz == null) {
                    line.time.label = "—";
                    line.sub.label = _("Unknown zone");
                    continue;
                }
                var there = now.to_timezone (tz);
                line.time.label = Fmt.time (there, cfg.use_24h);
                /* compare calendar dates, not 24-hour spans */
                var d_here = new DateTime.utc (now.get_year (), now.get_month (), now.get_day_of_month (), 0, 0, 0);
                var d_there = new DateTime.utc (there.get_year (), there.get_month (), there.get_day_of_month (), 0, 0, 0);
                int days = (int) (d_there.difference (d_here) / TimeSpan.DAY);
                string day = days == 0 ? _("Today") : (days > 0 ? _("Tomorrow") : _("Yesterday"));
                line.sub.label = "%s · %s".printf (day, line.clock.offset_text (now));
            }
        }
    }
}
