// SPDX-License-Identifier: GPL-2.0-or-later

/* The panel clock. Looks and formats like Budgie's own clock applet (time,
 * then the locale's date; custom format and time zone; vertical panels), with
 * a bell while an alarm is set. Click for the popover. */

namespace ExtendedClock {

    public class AppletPlugin : Budgie.Plugin, Peas.ExtensionBase {
        public Budgie.Applet get_panel_widget (string uuid) {
            return new ClockApplet (uuid);
        }
    }

    public class ClockApplet : Budgie.Applet {
        public string uuid { get; set; }

        private Config cfg;
        private AlarmStore store;
        private AlarmClient client;
        private Ticker ticker;

        private Gtk.EventBox event_box;
        private Gtk.Box layout;
        private Gtk.Image bell;
        private Gtk.Label clock_label;
        private Gtk.Label seconds_label;
        private Gtk.Label date_label;
        private Gtk.Orientation orient = Gtk.Orientation.HORIZONTAL;

        private ClockPopover popover;
        private unowned Budgie.PopoverManager? manager = null;

        public ClockApplet (string uuid) {
            Object (uuid: uuid);
            cfg = Config.get_default ();
            store = AlarmStore.get_default ();
            client = AlarmClient.get_default ();
            get_style_context ().add_class ("budgie-clock-applet");

            /* same widgets and spacing as Budgie's clock */
            layout = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 2);
            bell = new Gtk.Image.from_icon_name ("alarm-symbolic", Gtk.IconSize.MENU);
            bell.no_show_all = true;
            bell.margin_end = 2;
            clock_label = new Gtk.Label ("");
            clock_label.justify = Gtk.Justification.CENTER;
            seconds_label = new Gtk.Label ("");
            seconds_label.get_style_context ().add_class ("dim-label");
            seconds_label.no_show_all = true;
            date_label = new Gtk.Label ("");
            date_label.no_show_all = true;
            foreach (var w in new Gtk.Widget[] { bell, clock_label, seconds_label, date_label }) {
                w.valign = Gtk.Align.CENTER;
                layout.pack_start (w, false, false, 0);
            }

            event_box = new Gtk.EventBox ();
            event_box.add (layout);
            add (event_box);

            Ui.style (bell, "image.ec-ringing { color: @warning_color; }");

            popover = new ClockPopover (event_box);
            event_box.button_press_event.connect ((e) => {
                if (e.button != 1) return Gdk.EVENT_PROPAGATE;
                if (popover.get_visible ()) popover.hide ();
                else if (manager != null) manager.show_popover (event_box);
                return Gdk.EVENT_STOP;
            });

            ticker = new Ticker (false);
            ticker.tick.connect (update_clock);

            /* these outlive the applet, so let go of them when it's removed */
            Ui.tie (this, cfg, cfg.changed.connect (on_cfg_changed));
            Ui.tie (this, store, store.changed.connect (update_bell));
            Ui.tie (this, client, client.ringing_changed.connect (update_bell));
            destroy.connect (() => {
                ticker.stop ();
                popover.destroy ();
            });

            on_cfg_changed ();
            show_all ();

            /* rings any alarms set up earlier; quits again by itself if there are none */
            Idle.add (() => { Service.ensure_running (); return Source.REMOVE; });
        }

        public override void panel_position_changed (Budgie.PanelPosition position) {
            bool vertical = position == Budgie.PanelPosition.LEFT || position == Budgie.PanelPosition.RIGHT;
            orient = vertical ? Gtk.Orientation.VERTICAL : Gtk.Orientation.HORIZONTAL;
            clock_label.set_line_wrap (vertical);
            clock_label.set_max_width_chars (vertical ? 1 : -1);
            layout.orientation = orient;
            seconds_label.label = "";
            update_clock ();
        }

        private void on_cfg_changed () {
            bool custom = cfg.panel_use_custom_format;
            date_label.visible = cfg.panel_show_date && !custom;
            seconds_label.visible = cfg.panel_show_seconds && !custom && orient == Gtk.Orientation.VERTICAL;
            var f = cfg.panel_format;
            ticker.seconds = custom ? (f.contains ("%S") || f.contains ("%T") || f.contains ("%r"))
                                    : cfg.panel_show_seconds;
            update_clock ();
            update_bell ();
        }

        private static void set_if_changed (Gtk.Label l, string markup) {
            if (l.label != markup) l.set_markup (markup);
        }

        private void update_clock () {
            var now = new DateTime.now (cfg.panel_time_zone ());
            bool horiz = orient == Gtk.Orientation.HORIZONTAL;

            string format;
            if (cfg.panel_use_custom_format) {
                format = cfg.panel_format;
            } else {
                format = cfg.use_24h ? "%H:%M" : "%l:%M";
                if (horiz && cfg.panel_show_seconds) format += ":%S";
                if (!cfg.use_24h) format += " %p";
            }
            var text = Markup.escape_text ((now.format (format) ?? "").strip ().replace (" ", ""));
            set_if_changed (clock_label, horiz ? text : "<small>%s</small>".printf (text));

            if (date_label.visible)
                set_if_changed (date_label, now.format (horiz ? "%x" : "<small>%b %d</small>") ?? "");
            if (seconds_label.visible)
                set_if_changed (seconds_label, now.format ("<big>%S</big>") ?? "");

            event_box.tooltip_text = Fmt.long_date (now);
        }

        private void update_bell () {
            bool ringing = client.any_ringing ();
            bell.visible = cfg.panel_show_bell && (ringing || store.any_enabled ());
            var sc = bell.get_style_context ();
            if (ringing) sc.add_class ("ec-ringing"); else sc.remove_class ("ec-ringing");

            var next = store.next_ring (new DateTime.now_local ());
            bell.tooltip_text = next != null
                ? _("Next alarm: %s %s").printf (next.format ("%a"), Fmt.time (next, cfg.use_24h)) : null;
        }

        public override void update_popovers (Budgie.PopoverManager? manager) {
            manager.register_popover (event_box, popover);
            this.manager = manager;
        }

        public override bool supports_settings () { return true; }

        public override Gtk.Widget? get_settings_ui () { return new AppletSettings (); }
    }
}

/* data/ExtendedClockApplet.plugin.in's Description, listed here because xgettext
 * can't read .plugin files. Keep the two the same or the translation is lost. */
public const string EXTENDED_CLOCK_APPLET_DESCRIPTION = N_("Panel clock with calendar, sun times, alarms and timers");

[ModuleInit]
public void peas_register_types (TypeModule module) {
    ExtendedClock.I18n.init ();
    var objmodule = module as Peas.ObjectModule;
    objmodule.register_extension_type (typeof (Budgie.Plugin), typeof (ExtendedClock.AppletPlugin));
}
