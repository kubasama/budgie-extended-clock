// SPDX-License-Identifier: GPL-2.0-or-later

/* The widget's page in Budgie Desktop Settings → Raven. Every control is
 * bound to a Config (or MonitorConfig) property both ways.
 *
 *   General    where to show it, location, and what both places share
 *   Clock      what the desktop clock shows
 *   Look       its fonts and colours
 *   Monitors   which screens, and where on them
 *
 * The last three only matter for the desktop clock, and grey out without it. */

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
            stack.add_titled (PrefsGrid.scrolled (build_general_page ()), "general", _("General"));
            var clock = build_clock_page ();
            var look = build_look_page ();
            var monitors = build_monitor_page ();
            foreach (var page in new Gtk.Widget[] { clock, look, monitors })
                cfg.bind_property ("show-on-desktop", page, "sensitive", BindingFlags.SYNC_CREATE);
            stack.add_titled (PrefsGrid.scrolled (clock), "clock", _("Clock"));
            stack.add_titled (PrefsGrid.scrolled (look), "look", _("Look"));
            stack.add_titled (PrefsGrid.scrolled (monitors), "monitors", _("Monitors"));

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

        private Gtk.Widget build_general_page () {
            var g = new PrefsGrid (cfg);
            g.switch_row (_("Show in Raven"), "show-in-raven");
            g.switch_row (_("Show on the desktop"), "show-on-desktop");
            g.switch_row (_("24-hour clock"), "use-24h");

            g.section (_("Location"));
            g.location_rows ();

            g.section (_("Sun times"));
            g.twilight_row (_("Dawn / dusk"), "twilight", IconKind.DAWN);
            g.switch_row (_("Golden hour (ends / starts)"), "show-golden-hour", IconKind.GOLDEN);
            g.switch_row (_("Day length"), "show-day-length", IconKind.DAY_LENGTH);
            g.hint (_("Morning on the left, evening on the right. Civil dusk is when it's really dark enough for lights; astronomical is full night."));

            g.section (_("In Raven"));
            var graph = new PrefsGrid (cfg);
            graph.margin = 0;
            graph.switch_row (_("Sun graph"), "raven-show-graph");
            var hours = graph.graph_hours_row ("raven-graph-hours");
            cfg.bind_property ("raven-show-graph", hours, "sensitive", BindingFlags.SYNC_CREATE);
            cfg.bind_property ("show-in-raven", graph, "sensitive", BindingFlags.SYNC_CREATE);
            g.wide (graph);
            return g;
        }

        private Gtk.Widget build_clock_page () {
            var g = new PrefsGrid (cfg);
            g.section (_("Time"));
            g.switch_row (_("Show seconds"), "show-seconds");
            g.section (_("Date"));
            g.switch_row (_("Show date"), "show-date");
            /* xgettext:no-c-format */
            var tip = _("strftime codes: %A weekday, %a short weekday, %-d day, %B month, %b short month, %Y year");
            var fmt = g.entry_row (_("Format"), "date-format", tip);
            cfg.bind_property ("show-date", fmt, "sensitive", BindingFlags.SYNC_CREATE);
            /* Translators: the star, not Sunday */
            g.section (_("Sun"));
            g.switch_row (_("Show sun times"), "show-sun", IconKind.SUN);
            return g;
        }

        private Gtk.Widget build_look_page () {
            var g = new PrefsGrid (cfg);
            g.section (_("Time"));
            g.font_row (_("Font"), "time-font");
            g.color_row (_("Colour"), "time-color");
            g.section (_("Date and sun rows"));
            g.font_row (_("Font"), "date-font");
            g.color_row (_("Colour"), "date-color");
            g.section (_("Effects"));
            g.switch_row (_("Drop shadow"), "shadow");
            return g;
        }

        private Gtk.Widget build_monitor_page () {
            var outer = new Gtk.Box (Gtk.Orientation.VERTICAL, 10);
            outer.margin = 10;
            outer.pack_start (PrefsGrid.text (_("Tick the screens to show the clock on. Select one to place it.")), false, false, 0);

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
            outer.pack_start (PrefsGrid.text (_("Drag the clock, or click where it should go. The dashed thirds decide which corner or edge it sticks to."), true), false, false, 0);

            /* bound to the selected monitor in select_monitor (), not here */
            var og = new PrefsGrid (cfg);
            og.margin = 0;
            og.row_spacing = 8;
            mon_controls = og;
            sp_off_x = new Gtk.SpinButton.with_range (0, 4000, 1);
            sp_off_y = new Gtk.SpinButton.with_range (0, 4000, 1);
            sp_scale = new Gtk.SpinButton.with_range (25, 500, 5);
            og.row (_("From the side (px)"), sp_off_x);
            og.row (_("From top/bottom (px)"), sp_off_y);
            og.row (_("Size (%)"), sp_scale);
            var all_btn = new Gtk.Button.with_label (_("Use on all monitors"));
            all_btn.tooltip_text = _("Copy this position and size to every other monitor");
            all_btn.halign = Gtk.Align.START;
            all_btn.clicked.connect (() => {
                if (current == null) return;
                cfg.monitors.foreach ((id, mc) => { if (mc != current) mc.copy_position_from (current); });
            });
            og.wide (all_btn);
            og.switch_row (_("Show on newly connected monitors"), "show-on-new-monitors");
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
                    entry != null ? Markup.escape_text (entry.describe ()) : _("not connected")));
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
