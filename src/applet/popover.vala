// SPDX-License-Identifier: GPL-2.0-or-later

/* The applet's menu (a popover): the sections from Config.popover_sections in order,
 * separated by lines. Same spacing as the screenshot applet: 10 px around,
 * 8 px between parts. Rebuilt only when the section list changes; each
 * section keeps itself up to date. */

namespace ExtendedClock {

    public class ClockPopover : Budgie.Popover {
        private Config cfg;
        private Gtk.Box root;
        private string built_for = "";   /* sections, and whether any world clocks */

        public ClockPopover (Gtk.Widget relative_to) {
            Object (relative_to: relative_to);
            cfg = Config.get_default ();
            get_style_context ().add_class ("extended-clock-popover");

            root = new Gtk.Box (Gtk.Orientation.VERTICAL, 8);
            root.margin = 10;
            root.set_size_request (300, -1);
            add (root);

            rebuild ();
            Ui.tie (this, cfg, cfg.changed.connect (() => { if (key () != built_for) rebuild (); }));
        }

        private string key () {
            return cfg.popover_sections + (cfg.has_world_clocks () ? "+clocks" : "");
        }

        private void rebuild () {
            built_for = key ();
            foreach (var c in root.get_children ()) c.destroy ();
            bool first = true;
            bool any_clocks = cfg.has_world_clocks ();
            foreach (var sec in Section.parse (cfg.popover_sections)) {
                if (!sec.shown) continue;
                Gtk.Widget w;
                switch (sec.id) {
                case "calendar": w = new MonthView (); break;
                case "sungraph": 
                    w = new SunGraph ("graph-hours",
                        _("Set your location in the Extended Clock applet settings to see the sun graph"));
                    break;
                case "sun":      w = new SunTiles (); break;
                case "clocks":
                    if (!any_clocks) continue;   /* nothing to show yet */
                    w = new WorldClocks ();
                    break;
                case "alarms":   w = new AlarmSection (); break;
                default:         continue;
                }
                if (!first) root.pack_start (new Gtk.Separator (Gtk.Orientation.HORIZONTAL), false, false, 2);
                root.pack_start (w, false, false, 0);
                first = false;
            }
            if (first) {
                root.pack_start (Ui.placeholder (_("All sections are switched off in the settings"), 18), false, false, 0);
            }
            root.show_all ();
        }
    }

    /* Today's sun times as even tiles, like the screenshot applet's mode
     * buttons: icon, time, and what it is underneath. Sunrise and sunset,
     * plus whichever extras are switched on, up to four to a line. */
    public class SunTiles : Gtk.Box {
        private Config cfg;
        private Gtk.FlowBox tiles;
        private Gtk.Label hint;

        public SunTiles () {
            Object (orientation: Gtk.Orientation.VERTICAL, spacing: 0);
            cfg = Config.get_default ();

            tiles = new Gtk.FlowBox ();
            tiles.homogeneous = true;
            tiles.selection_mode = Gtk.SelectionMode.NONE;
            tiles.min_children_per_line = 2;
            tiles.max_children_per_line = 4;
            tiles.column_spacing = 4;
            tiles.row_spacing = 4;
            tiles.can_focus = false;
            pack_start (tiles, false, false, 0);

            hint = Ui.placeholder (_("Set your location in the Extended Clock applet settings to see sun times"), 12);
            hint.no_show_all = true;
            pack_start (hint, false, false, 0);

            Ui.tie (this, cfg, cfg.changed.connect (refresh));
            map.connect (refresh);
            refresh ();
        }

        private void tile (IconKind kind, string time, string caption, double fraction = 0.5) {
            var box = new Gtk.Box (Gtk.Orientation.VERTICAL, 2);
            box.margin = 4;
            var icon = new FlatIcon (kind);
            icon.shadow = false;
            icon.set_pixel_size (24);
            icon.fraction = fraction;
            icon.halign = Gtk.Align.CENTER;
            box.pack_start (icon, false, false, 2);

            var t = new Gtk.Label (time);
            t.attributes = Layout.attrs (null);
            box.pack_start (t, false, false, 0);

            var c = Ui.dim_label (null);
            c.set_markup ("<small>%s</small>".printf (Markup.escape_text (caption)));
            box.pack_start (c, false, false, 0);

            var child = new Gtk.FlowBoxChild ();
            child.can_focus = false;
            child.add (box);
            tiles.add (child);
        }

        private void refresh () {
            foreach (var c in tiles.get_children ()) c.destroy ();
            bool has = cfg.has_location ();
            hint.visible = !has;
            tiles.visible = has;
            if (!has) return;

            var now = new DateTime.now_local ();
            var d = SunDay.for_day (now, cfg.latitude, cfg.longitude, cfg.menu_twilight);
            bool h24 = cfg.use_24h;

            switch (d.sun.state) {
            case SunState.POLAR_DAY:
                tile (IconKind.SUN, _("all day"), _("Polar day"));
                break;
            case SunState.POLAR_NIGHT:
                tile (IconKind.MOON, _("all day"), _("Polar night"));
                break;
            default:
                tile (IconKind.SUN, Fmt.time (d.sun.rise_time, h24), _("Sunrise"));
                tile (IconKind.MOON, Fmt.time (d.sun.set_time, h24), _("Sunset"));
                break;
            }
            if (d.twilight != null) {
                tile (IconKind.DAWN, Fmt.time (d.twilight.rise_time, h24), _("Dawn"));
                tile (IconKind.DUSK, Fmt.time (d.twilight.set_time, h24), _("Dusk"));
            }
            if (cfg.menu_golden_hour) {
                tile (IconKind.GOLDEN, Fmt.time (d.golden.rise_time, h24), _("Golden ends"));
                tile (IconKind.GOLDEN, Fmt.time (d.golden.set_time, h24), _("Golden starts"));
            }
            if (cfg.menu_day_length)
                tile (IconKind.DAY_LENGTH, Fmt.hours (d.day_hours), _("Daylight"), d.day_hours / 24.0);
            tiles.show_all ();
        }
    }
}
