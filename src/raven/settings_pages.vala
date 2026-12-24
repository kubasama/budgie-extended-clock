// SPDX-License-Identifier: GPL-2.0-or-later

/* The desktop clock's page in Budgie Desktop Settings → Raven. Every control
 * is bound to a Config (or MonitorConfig) property both ways. */

namespace ExtendedClock {

    public class SettingsPages : Gtk.Box {
        private const BindingFlags BOTH = PrefsGrid.BOTH;

        private Config cfg;
        private uint monitors_changed_id = 0;

        /* monitors */
        private Gtk.ListBox mon_list;
        private HashTable<string, MonitorEntry> connected =
            new HashTable<string, MonitorEntry> (str_hash, str_equal);
        private MonitorConfig? current = null;
        private Binding[] mon_bindings = {};
        private PositionPreview preview;
        private Gtk.SpinButton sp_off_x;
        private Gtk.SpinButton sp_off_y;
        private Gtk.SpinButton sp_scale;
        private Gtk.Widget mon_controls;

        public SettingsPages () {
            Object (orientation: Gtk.Orientation.VERTICAL, spacing: 0);
            cfg = Config.get_default ();

            var stack = new Gtk.Stack ();
            stack.transition_type = Gtk.StackTransitionType.CROSSFADE;
            stack.vhomogeneous = false;
            stack.add_titled (PrefsGrid.scrolled (build_clock_page ()), "clock", "Clock");
            stack.add_titled (PrefsGrid.scrolled (build_sun_page ()), "sun", "Sun");
            stack.add_titled (PrefsGrid.scrolled (build_look_page ()), "look", "Look");
            stack.add_titled (PrefsGrid.scrolled (build_monitor_page ()), "monitors", "Monitors");

            var switcher = new Gtk.StackSwitcher ();
            switcher.stack = stack;
            switcher.halign = Gtk.Align.CENTER;
            switcher.margin_top = 6;
            switcher.margin_bottom = 6;
            pack_start (switcher, false, false, 0);
            pack_start (stack, true, true, 0);

            rebuild_monitor_list ();

            /* cfg and the display outlive this page */
            Ui.tie (this, cfg, cfg.reloaded.connect (rebuild_monitor_list));
            Ui.tie (this, cfg, cfg.changed.connect (refresh_preview));
            var display = Gdk.Display.get_default ();
            Ui.tie (this, display, display.monitor_added.connect (on_monitors_changed));
            Ui.tie (this, display, display.monitor_removed.connect (on_monitors_changed));
            destroy.connect (() => Timers.cancel (ref monitors_changed_id));
            show_all ();
        }

        /* monitor details arrive in several steps on Wayland: one rebuild after they settle */
        private void on_monitors_changed () {
            Timers.cancel (ref monitors_changed_id);
            monitors_changed_id = Timeout.add (500, () => {
                monitors_changed_id = 0;
                rebuild_monitor_list ();
                return Source.REMOVE;
            });
        }

        /* ---- pages ---- */

        private Gtk.Widget build_clock_page () {
            var g = new PrefsGrid (cfg);
            g.section ("Time");
            g.switch_row ("24-hour clock", "use-24h");
            g.switch_row ("Show seconds", "show-seconds");
            g.section ("Date");
            g.switch_row ("Show date", "show-date");
            var fmt = g.entry_row ("Format", "date-format",
                "strftime codes: %A weekday, %a short weekday, %-d day, %B month, %b short month, %Y year");
            cfg.bind_property ("show-date", fmt, "sensitive", BindingFlags.SYNC_CREATE);
            return g;
        }

        private Gtk.Widget build_sun_page () {
            /* none of this depends on show-sun: the Raven widget uses it
             * even when the desktop clock shows no sun rows */
            var g = new PrefsGrid (cfg);

            g.section ("Location");
            g.location_rows ();

            g.section ("Sunrise / sunset");
            g.switch_row ("Show on the desktop", "show-sun", IconKind.SUN);

            g.section ("Extra rows");
            g.twilight_row ("Dawn / dusk", "twilight", IconKind.DAWN);
            g.switch_row ("Golden hour (ends / starts)", "show-golden-hour", IconKind.GOLDEN);
            g.switch_row ("Day length", "show-day-length", IconKind.DAY_LENGTH);
            g.hint ("Morning on the left, evening on the right. Civil dusk is when it's really " +
                    "dark enough for lights; astronomical is full night.");
            return g;
        }

        private Gtk.Widget build_look_page () {
            var g = new PrefsGrid (cfg);
            g.section ("Time");
            g.font_row ("Font", "time-font");
            g.color_row ("Colour", "time-color");
            g.section ("Date and sun rows");
            g.font_row ("Font", "date-font");
            g.color_row ("Colour", "date-color");
            g.section ("Effects");
            g.switch_row ("Drop shadow", "shadow");
            return g;
        }

        private Gtk.Widget build_monitor_page () {
            var outer = new Gtk.Box (Gtk.Orientation.VERTICAL, 10);
            outer.margin = 10;
            outer.pack_start (PrefsGrid.text ("Tick the screens to show the clock on. Select one to place it."), false, false, 0);

            mon_list = new Gtk.ListBox ();
            mon_list.selection_mode = Gtk.SelectionMode.SINGLE;
            mon_list.row_selected.connect ((row) => {
                select_monitor (row != null ? row.get_data<string> ("monitor-id") : null);
            });
            var frame = new Gtk.Frame (null);
            frame.add (mon_list);
            outer.pack_start (frame, false, false, 0);

            preview = new PositionPreview ();
            var pframe = new Gtk.Frame (null);
            pframe.add (preview);
            outer.pack_start (pframe, false, false, 0);
            outer.pack_start (PrefsGrid.text ("Drag the clock, or click where it should go. The dashed thirds " +
                                    "decide which corner or edge it sticks to.", true), false, false, 0);

            /* bound to the selected monitor in select_monitor (), not here */
            var og = new PrefsGrid (cfg);
            og.margin = 0;
            og.row_spacing = 8;
            mon_controls = og;
            sp_off_x = new Gtk.SpinButton.with_range (0, 4000, 1);
            sp_off_y = new Gtk.SpinButton.with_range (0, 4000, 1);
            sp_scale = new Gtk.SpinButton.with_range (25, 500, 5);
            og.row ("From the side (px)", sp_off_x);
            og.row ("From top/bottom (px)", sp_off_y);
            og.row ("Size (%)", sp_scale);
            var all_btn = new Gtk.Button.with_label ("Use on all monitors");
            all_btn.tooltip_text = "Copy this position and size to every other monitor";
            all_btn.halign = Gtk.Align.START;
            all_btn.clicked.connect (() => {
                if (current == null) return;
                cfg.monitors.foreach ((id, mc) => { if (mc != current) mc.copy_position_from (current); });
            });
            og.wide (all_btn);
            og.switch_row ("Show on newly connected monitors", "show-on-new-monitors");
            outer.pack_start (og, false, false, 0);
            return outer;
        }

        /* ---- monitors ---- */

        public void rebuild_monitor_list () {
            var keep = selected_id ();
            foreach (var c in mon_list.get_children ()) c.destroy ();

            /* connected screens first, then remembered ones */
            connected.remove_all ();
            var ids = new GenericArray<string> ();
            var scanned = Monitors.scan (Gdk.Display.get_default ());
            foreach (var e in scanned.data) {
                connected.insert (e.id, e);
                ids.add (e.id);
            }
            var known = cfg.monitors.get_keys ();
            known.sort (strcmp);
            foreach (var id in known) if (!connected.contains (id)) ids.add (id);

            Gtk.ListBoxRow? select = null;
            foreach (var id in ids.data) {
                var entry = connected.lookup (id);
                var check = new Gtk.CheckButton ();
                cfg.get_monitor (id).bind_property ("enabled", check, "active", BOTH);
                var label = new Gtk.Label (null);
                label.set_markup ("%s  <span alpha=\"60%%\">%s</span>".printf (
                    Markup.escape_text (id),
                    entry != null ? Markup.escape_text (entry.describe ()) : "not connected"));
                label.xalign = 0;
                label.ellipsize = Pango.EllipsizeMode.MIDDLE;

                var box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 10);
                box.margin = 6;
                box.pack_start (check, false, false, 0);
                box.pack_start (label, true, true, 0);
                var r = new Gtk.ListBoxRow ();
                r.set_data<string> ("monitor-id", id);
                r.add (box);
                mon_list.add (r);
                if (id == keep || select == null) select = r;
            }
            mon_list.show_all ();
            if (select != null) mon_list.select_row (select);
            else select_monitor (null);
        }

        private string? selected_id () {
            var row = mon_list.get_selected_row ();
            return row != null ? row.get_data<string> ("monitor-id") : null;
        }

        /* point the offset/size controls and the preview at one monitor */
        private void select_monitor (string? id) {
            foreach (var b in mon_bindings) b.unbind ();
            mon_bindings = {};
            current = id != null ? cfg.get_monitor (id) : null;
            mon_controls.sensitive = current != null;
            if (current != null) {
                mon_bindings += current.bind_property ("offset-x", sp_off_x, "value", BOTH);
                mon_bindings += current.bind_property ("offset-y", sp_off_y, "value", BOTH);
                mon_bindings += current.bind_property ("scale", sp_scale, "value", BOTH);
                mon_bindings += current.bind_property ("position", sp_off_x, "sensitive", BindingFlags.SYNC_CREATE,
                    (b, from, ref to) => { to.set_boolean (((Anchor) from.get_enum ()).has_x ()); return true; });
                mon_bindings += current.bind_property ("position", sp_off_y, "sensitive", BindingFlags.SYNC_CREATE,
                    (b, from, ref to) => { to.set_boolean (((Anchor) from.get_enum ()).has_y ()); return true; });
            }
            refresh_preview ();
        }

        private void refresh_preview () {
            if (current == null) { preview.set_target (null, 1920, 1080, 10, 10); return; }
            var entry = connected.lookup (selected_id () ?? "");
            int mw = 1920, mh = 1080;
            if (entry != null) { mw = entry.monitor.geometry.width; mh = entry.monitor.geometry.height; }
            int cw, ch;
            Layout.estimate (cfg, current, get_pango_context (), out cw, out ch);
            preview.set_target (current, mw, mh, cw, ch);
        }
    }
}
