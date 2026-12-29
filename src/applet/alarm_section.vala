// SPDX-License-Identifier: GPL-2.0-or-later

/* Alarms and timers, laid out like the screenshot applet's history:
 *
 *   ▾ Alarms (2)
 *     06:45   Work                     [on] 🗑
 *             Weekdays · in 8 h 36 min
 *     9:58    Timer                         ✕
 *             10 min
 *        New alarm          New timer
 *
 * The add/edit form opens in place of the two buttons and closes again
 * after Add or Cancel. Click an alarm to edit it. While something rings,
 * its row shows Snooze and Dismiss. */

namespace ExtendedClock {

    public class AlarmSection : Gtk.Expander {
        private Config cfg;
        private AlarmStore store;
        private AlarmClient client;

        private Gtk.ListBox list;
        private Gtk.Box buttons;      /* New alarm | New timer; a form takes their place */
        private AlarmForm alarm_form;
        private TimerForm timer_form;

        /* the parts of each row that change by the second while the popover is open */
        private class LiveRow {
            public Alarm alarm;
            public Gtk.Label? countdown;   /* timers only */
            public Gtk.Label subtitle;
        }
        private LiveRow[] live = {};

        public AlarmSection () {
            Object (label: null);
            cfg = Config.get_default ();
            store = AlarmStore.get_default ();
            client = AlarmClient.get_default ();
            use_markup = true;
            cfg.bind_property ("alarms-expanded", this, "expanded", PrefsGrid.BOTH);

            var body = new Gtk.Box (Gtk.Orientation.VERTICAL, 4);
            body.margin_top = 6;

            list = new Gtk.ListBox ();
            list.selection_mode = Gtk.SelectionMode.NONE;
            list.activate_on_single_click = true;
            /* on the popover's own background, like the screenshot applet's history */
            Ui.transparent_list (list);
            var placeholder = Ui.placeholder (_("Your alarms and timers will show up here"), 18);
            placeholder.show ();
            list.set_placeholder (placeholder);
            list.row_activated.connect ((row) => {
                var a = row.get_data<Alarm> ("alarm");
                if (a == null || a.is_timer () || client.is_ringing (a.id)) return;
                alarm_form.edit (a);
                show_form (alarm_form);
            });
            body.pack_start (list, false, false, 0);

            alarm_form = new AlarmForm ();
            timer_form = new TimerForm ();

            /* bottom: [New alarm | New timer], or the form that replaces them;
             * proper buttons, so they stand out from the list above */
            var new_alarm = new Gtk.Button.with_label (_("New alarm"));
            var new_timer = new Gtk.Button.with_label (_("New timer"));
            foreach (var b in new Gtk.Button[] { new_alarm, new_timer }) {
                b.image = new Gtk.Image.from_icon_name ("list-add-symbolic", Gtk.IconSize.BUTTON);
                b.always_show_image = true;
            }
            new_alarm.clicked.connect (() => { alarm_form.reset (); show_form (alarm_form); });
            new_timer.clicked.connect (() => { timer_form.reset (); show_form (timer_form); });
            buttons = Ui.button_row ({ new_alarm, new_timer }, 6);
            buttons.margin_top = 4;
            buttons.margin_bottom = 2;
            body.pack_start (buttons, false, false, 0);

            /* plain show/hide: each sizes itself, nothing is clipped */
            foreach (var f in new Gtk.Widget[] { alarm_form, timer_form }) {
                f.show_all ();
                f.hide ();
                f.no_show_all = true;
                body.pack_start (f, false, false, 0);
            }
            alarm_form.done.connect (close_form);
            timer_form.done.connect (close_form);

            add (body);
            body.show_all ();

            Ui.tie (this, store, store.changed.connect (rebuild));
            Ui.tie (this, client, client.ringing_changed.connect (rebuild));
            Ui.tie (this, cfg, cfg.changed.connect (rebuild));
            map.connect (rebuild);
            unmap.connect (close_form);
            Ui.tick_while_mapped (this, true, update_live);
            rebuild ();
        }

        private void close_form () {
            alarm_form.hide ();
            timer_form.hide ();
            buttons.show ();
            /* let the popover shrink straight back */
            get_toplevel ().queue_resize ();
        }

        private void show_form (Gtk.Widget form) {
            buttons.hide ();
            (form == alarm_form ? (Gtk.Widget) timer_form : alarm_form).hide ();
            form.show ();
            form.grab_focus ();
        }

        /* ---- per-second updates ---- */

        private void update_live () {
            var now = new DateTime.now_local ();
            int64 now_secs = now.to_unix ();
            foreach (var r in live) {
                if (r.countdown != null)
                    r.countdown.label = Fmt.countdown (r.alarm.enabled ? r.alarm.due - now_secs : 0);
                r.subtitle.label = subtitle (r.alarm, now);
            }
        }

        /* "Weekdays · in 8 h 36 min", "10 min timer" */
        private string subtitle (Alarm a, DateTime now) {
            if (client.is_ringing (a.id)) return _("Ringing");
            if (a.is_timer ()) {
                /* Translators: %s is a length of time: "10 min timer" */
                return _("%s timer").printf (Fmt.duration (a.duration));
            }
            var days = Alarm.days_text (a.days);
            var next = a.next_after (now);
            if (next == null) return days;
            /* Translators: when it repeats, then how long until it rings: "Weekdays · in 8h 36m" */
            return _("%s · in %s").printf (days, Fmt.short_span (next.to_unix () - now.to_unix ()));
        }

        /* ---- list ---- */

        private void rebuild () {
            foreach (var c in list.get_children ()) c.destroy ();
            live = {};
            var now = new DateTime.now_local ();
            var alarms = store.sorted (now);
            foreach (var a in alarms.data) {
                var row = make_row (a, now);
                list.add (row);
                row.show_all ();
            }
            var title = "<b>%s</b>".printf (Markup.escape_text (_("Alarms")));
            if (alarms.length > 0) title += "  <span alpha=\"60%%\">(%u)</span>".printf (alarms.length);
            label = title;
        }

        private Gtk.ListBoxRow make_row (Alarm a, DateTime now) {
            bool ringing = client.is_ringing (a.id);
            bool dim = !a.enabled && !ringing;
            var lr = new LiveRow ();
            lr.alarm = a;

            var box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 8);
            box.margin = 4;

            /* the time, where the screenshot applet has its thumbnail */
            var time = new Gtk.Label (null);
            time.width_chars = 5;
            time.xalign = 0;
            var big = Layout.attrs (null, 0, 1.5);
            if (dim) big.insert (Pango.attr_foreground_alpha_new (0x6000));
            time.attributes = big;
            if (a.is_timer ()) {
                time.label = Fmt.countdown (a.due - now.to_unix ());
                lr.countdown = time;
            } else {
                time.label = a.time_text (cfg.use_24h);
            }
            box.pack_start (time, false, false, 0);

            var text = new Gtk.Box (Gtk.Orientation.VERTICAL, 2);
            text.valign = Gtk.Align.CENTER;
            var name = new Gtk.Label (a.title ());
            name.halign = Gtk.Align.START;
            name.ellipsize = Pango.EllipsizeMode.END;
            name.max_width_chars = 16;
            if (dim) name.get_style_context ().add_class ("dim-label");
            var sub = Ui.dim_label (subtitle (a, now));
            sub.halign = Gtk.Align.START;
            sub.ellipsize = Pango.EllipsizeMode.END;
            sub.max_width_chars = 22;
            lr.subtitle = sub;
            text.pack_start (name, false, false, 0);
            text.pack_start (sub, false, false, 0);
            box.pack_start (text, true, true, 0);

            var actions = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 4);
            actions.valign = Gtk.Align.CENTER;
            if (ringing) {
                var snooze = new Gtk.Button.with_label (_("Snooze"));
                snooze.clicked.connect (() => client.snooze (a.id));
                var dismiss = Ui.suggested_button (_("Dismiss"));
                dismiss.clicked.connect (() => client.dismiss (a.id));
                actions.pack_start (snooze, false, false, 0);
                actions.pack_start (dismiss, false, false, 0);
            } else if (a.is_timer ()) {
                var cancel = Ui.flat_icon_button ("window-close-symbolic", _("Cancel timer"), Gtk.IconSize.BUTTON);
                cancel.clicked.connect (() => store.remove (a.id));
                actions.pack_start (cancel, false, false, 0);
            } else {
                var sw = new Gtk.Switch ();
                sw.valign = Gtk.Align.CENTER;
                sw.active = a.enabled;
                sw.tooltip_text = _("On or off");
                sw.notify["active"].connect (() => {
                    a.enabled = sw.active;
                    if (sw.active) Service.ensure_running ();
                });
                actions.pack_start (sw, false, false, 0);
            }
            box.pack_end (actions, false, false, 0);
            live += lr;

            var row = new Gtk.ListBoxRow ();
            row.set_data<Alarm> ("alarm", a);
            row.activatable = !a.is_timer () && !ringing;
            if (row.activatable) row.tooltip_text = _("Click to edit or delete");
            row.add (box);
            return row;
        }
    }

    /* ---- forms, in the screenshot applet's option-row style ---- */

    /* Option rows over a row of buttons; done () when finished either way */
    public abstract class AlarmFormBase : Gtk.Box {
        public signal void done ();

        protected PrefsGrid grid;

        construct {
            orientation = Gtk.Orientation.VERTICAL;
            spacing = 8;
            margin_top = 4;
            grid = new PrefsGrid (null);
            grid.margin = 0;
            grid.margin_start = grid.margin_end = 4;
            grid.row_spacing = 8;
            pack_start (grid, false, false, 0);
        }

        protected Gtk.Button cancel_button () {
            var b = Ui.flat_button (_("Cancel"));
            b.clicked.connect (() => done ());
            return b;
        }

        /* linked strip of narrow buttons: day letters, timer presets */
        protected static Gtk.Box linked () {
            var box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0);
            box.get_style_context ().add_class (Gtk.STYLE_CLASS_LINKED);
            return box;
        }
    }

    /* Time        [ 07:00 ]
     * Repeat      [M T W T F S S]
     * Label       [         ]
     *     Cancel        Add
     * The time is typed: 7:30, 0730, 19.30, 7:30pm all work. No days = once. */
    public class AlarmForm : AlarmFormBase {
        private Gtk.Entry en_time;
        private Gtk.ToggleButton[] days = {};
        private Gtk.Entry en_label;
        private Gtk.Button bt_save;
        private Gtk.Button bt_delete;
        private Alarm? editing = null;

        public AlarmForm () {
            en_time = Ui.short_entry (_("e.g. 7:30, 0730 or 7:30pm"));
            en_time.activate.connect (save);
            grid.row (_("Time"), en_time);

            var day_box = linked ();
            day_box.tooltip_text = _("No days: rings once");
            for (int i = 0; i < 7; i++) {
                var day = Fmt.weekday (i);
                var name = day.format ("%a") ?? "?";
                var b = new Gtk.ToggleButton.with_label (name.get_char (0).toupper ().to_string ());
                b.tooltip_text = day.format ("%A");
                b.focus_on_click = false;
                Ui.narrow (b);
                days += b;
                day_box.pack_start (b, false, false, 0);
            }
            grid.row (_("Repeat"), day_box);

            en_label = new Gtk.Entry ();
            en_label.width_chars = 12;
            en_label.placeholder_text = _("optional");
            en_label.activate.connect (save);
            grid.row (_("Label"), en_label);

            bt_delete = Ui.flat_button (_("Delete"));
            bt_delete.get_style_context ().add_class (Gtk.STYLE_CLASS_DESTRUCTIVE_ACTION);
            bt_delete.no_show_all = true;
            bt_delete.clicked.connect (() => {
                if (editing != null) AlarmStore.get_default ().remove (editing.id);
                done ();
            });
            bt_save = Ui.suggested_button (_("Add"));
            bt_save.clicked.connect (save);
            pack_start (Ui.button_row ({ bt_delete, cancel_button (), bt_save }), false, false, 0);
        }

        public override void grab_focus () { en_time.grab_focus (); }

        /* "7:30", "0730", "19.30", "7", "7:30pm", "7 pm" → hour, minute */
        public static bool parse_time (string text, out int hour, out int minute) {
            hour = minute = 0;
            var s = text.strip ().down ().replace (" ", "");
            bool pm = s.has_suffix ("pm") || s.has_suffix ("p");
            bool am = s.has_suffix ("am") || s.has_suffix ("a");
            s = s.replace ("pm", "").replace ("am", "").replace ("p", "").replace ("a", "");
            s = s.replace (".", ":").replace ("h", ":");
            string hs, ms;
            if (s.contains (":")) {
                var parts = s.split (":");
                if (parts.length != 2) return false;
                hs = parts[0]; ms = parts[1] == "" ? "0" : parts[1];
            } else if (s.length >= 3) {
                hs = s.substring (0, s.length - 2); ms = s.substring (s.length - 2);
            } else {
                hs = s; ms = "0";
            }
            int64 h = 0, m = 0;
            if (!int64.try_parse (hs, out h)) return false;
            if (!int64.try_parse (ms, out m)) return false;
            if (pm || am) {
                if (h < 1 || h > 12) return false;
                h = (h % 12) + (pm ? 12 : 0);
            }
            if (h < 0 || h > 23 || m < 0 || m > 59) return false;
            hour = (int) h;
            minute = (int) m;
            return true;
        }

        private void save () {
            int h, m;
            if (!parse_time (en_time.text != "" ? en_time.text : en_time.placeholder_text, out h, out m)) {
                Ui.flag_error (en_time);
                return;
            }
            int mask = 0;
            for (int i = 0; i < 7; i++) if (days[i].active) mask |= 1 << i;

            var store = AlarmStore.get_default ();
            var a = editing ?? new Alarm ();
            a.freeze_notify ();
            a.hour = h;
            a.minute = m;
            a.days = mask;
            a.label = en_label.text.strip ();
            a.enabled = true;
            a.thaw_notify ();
            /* new, or the one being edited was deleted meanwhile */
            if (editing == null || store.find (a.id) == null) store.add (a);
            Service.ensure_running ();
            done ();
        }

        public void edit (Alarm a) {
            editing = a;
            en_time.text = "%02d:%02d".printf (a.hour, a.minute);
            for (int i = 0; i < 7; i++) days[i].active = (a.days & (1 << i)) != 0;
            en_label.text = a.label;
            bt_save.label = _("Save");
            bt_delete.show ();
        }

        /* a fresh alarm: suggest the next full hour, once */
        public void reset () {
            editing = null;
            en_time.text = "";
            en_time.placeholder_text = "%02d:00".printf (new DateTime.now_local ().add_hours (1).get_hour ());
            foreach (var b in days) b.active = false;
            en_label.text = "";
            bt_save.label = _("Add");
            bt_delete.hide ();
        }
    }

    /* Quick start [5][10][15][30]   ← start straight away
     * Minutes     [   ]
     *     Cancel        Start */
    public class TimerForm : AlarmFormBase {
        private const int[] PRESETS = { 5, 10, 15, 30 };

        private Gtk.Entry en_minutes;

        public TimerForm () {
            var presets = linked ();
            foreach (var m in PRESETS) {
                var b = new Gtk.Button.with_label ("%d".printf (m));
                b.tooltip_text = dngettext (GETTEXT_DOMAIN, "Start a %d minute timer", "Start a %d-minute timer", m).printf (m);
                Ui.narrow (b);
                b.clicked.connect (() => start (m * 60));
                presets.pack_start (b, false, false, 0);
            }
            grid.row (_("Quick start"), presets);

            en_minutes = Ui.short_entry (_("Minutes, or m:ss"));
            en_minutes.activate.connect (start_typed);
            grid.row (_("Minutes"), en_minutes);

            var go = Ui.suggested_button (_("Start"));
            go.clicked.connect (start_typed);
            pack_start (Ui.button_row ({ cancel_button (), go }), false, false, 0);
        }

        public override void grab_focus () { en_minutes.grab_focus (); }

        /* "25" = 25 min, "1:30" = 1 min 30 s */
        public static int parse_seconds (string text) {
            var s = text.strip ();
            int64 a = 0, b = 0;
            if (s.contains (":")) {
                var p = s.split (":");
                if (p.length != 2) return 0;
                if (!int64.try_parse (p[0], out a) || !int64.try_parse (p[1], out b)) return 0;
                return (int) (a * 60 + b).clamp (0, 999 * 60);
            }
            if (!int64.try_parse (s, out a)) return 0;
            return (int) (a * 60).clamp (0, 999 * 60);
        }

        private void start_typed () {
            int secs = parse_seconds (en_minutes.text);
            if (secs <= 0) {
                Ui.flag_error (en_minutes);
                return;
            }
            start (secs);
        }

        private void start (int seconds) {
            AlarmStore.get_default ().add (Alarm.new_timer (seconds, ""));
            Service.ensure_running ();
            done ();
        }

        public void reset () { en_minutes.text = ""; }
    }
}
