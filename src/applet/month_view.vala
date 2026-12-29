// SPDX-License-Identifier: GPL-2.0-or-later

/* The menu's calendar, in place of GtkCalendar:
 *
 *   December 2026                   Today  ‹  ›
 *   Mo  Tu  We  Th  Fr  Sa  Su
 *   30   1   2   3   4   5   6
 *    7  (8)  9  ...
 *
 * Today in the accent colour, other months' days faded, weekends a little
 * softer. Scroll or use the arrows to change month; Today jumps back. */

namespace ExtendedClock {

    public class MonthView : Gtk.Box {
        private const string CSS = """
            .ec-month { font-size: 1.15em; }
            .ec-weekday { font-size: 0.8em; opacity: 0.55; }
            .ec-day { border-radius: 999px; }
            .ec-day.ec-weekend { opacity: 0.75; }
            .ec-day.ec-other { opacity: 0.3; }
            .ec-day.ec-today {
                background-color: @theme_selected_bg_color;
                color: @theme_selected_fg_color;
                font-weight: bold;
                opacity: 1;
            }
        """;
        private const int CELL = 28;   /* square, so today is a circle */

        private Config cfg;
        private Gtk.Label title;
        private Gtk.Button today_button;
        private Gtk.Grid grid;
        /* made once; fill () only changes their text and classes */
        private Gtk.Label[] weekdays = new Gtk.Label[7];
        private Gtk.Label[] days = new Gtk.Label[42];
        private int year;
        private int month;   /* 1..12 */

        public MonthView () {
            Object (orientation: Gtk.Orientation.VERTICAL, spacing: 6);
            cfg = Config.get_default ();

            /* header: month and year, then Today ‹ › */
            var head = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 2);
            title = new Gtk.Label (null);
            title.xalign = 0;
            title.margin_start = 4;
            add_style (title, "ec-month");
            head.pack_start (title, true, true, 0);

            today_button = Ui.flat_button (_("Today"));
            today_button.no_show_all = true;
            today_button.clicked.connect (go_today);
            var prev = Ui.flat_icon_button ("go-previous-symbolic", _("Previous month"));
            var next = Ui.flat_icon_button ("go-next-symbolic", _("Next month"));
            prev.clicked.connect (() => shift (-1));
            next.clicked.connect (() => shift (1));
            head.pack_start (today_button, false, false, 0);
            head.pack_start (prev, false, false, 0);
            head.pack_start (next, false, false, 0);
            pack_start (head, false, false, 0);

            grid = new Gtk.Grid ();
            grid.column_homogeneous = true;
            grid.row_spacing = 2;
            grid.halign = Gtk.Align.FILL;
            for (int c = 0; c < 7; c++) {
                weekdays[c] = new Gtk.Label (null);
                add_style (weekdays[c], "ec-weekday");
                grid.attach (weekdays[c], c, 0, 1, 1);
            }
            var tnum = Layout.attrs (null);
            for (int i = 0; i < days.length; i++) {
                var l = new Gtk.Label (null);
                l.set_size_request (CELL, CELL);
                l.halign = Gtk.Align.CENTER;
                l.attributes = tnum;
                add_style (l, "ec-day");
                grid.attach (l, i % 7, 1 + i / 7, 1, 1);
                days[i] = l;
            }
            var ev = new Gtk.EventBox ();
            ev.add (grid);
            ev.add_events (Gdk.EventMask.SCROLL_MASK | Gdk.EventMask.SMOOTH_SCROLL_MASK);
            ev.scroll_event.connect ((e) => {
                double dx, dy;
                if (e.direction == Gdk.ScrollDirection.UP) shift (-1);
                else if (e.direction == Gdk.ScrollDirection.DOWN) shift (1);
                else if (e.get_scroll_deltas (out dx, out dy) && dy.abs () > 0.5) shift (dy < 0 ? -1 : 1);
                return Gdk.EVENT_STOP;
            });
            pack_start (ev, false, false, 0);

            Ui.tie (this, cfg, cfg.changed.connect (fill));
            map.connect (go_today);   /* back to today each time the menu opens */
            go_today ();
        }

        private static void add_style (Gtk.Widget w, string cls) {
            Ui.style (w, CSS);
            w.get_style_context ().add_class (cls);
        }

        private void go_today () {
            var now = new DateTime.now_local ();
            year = now.get_year ();
            month = now.get_month ();
            fill ();
        }

        private void shift (int by) {
            month += by;
            while (month < 1) { month += 12; year--; }
            while (month > 12) { month -= 12; year++; }
            fill ();
        }

        private static void set_class (Gtk.Widget w, string cls, bool on) {
            var sc = w.get_style_context ();
            if (on) sc.add_class (cls); else sc.remove_class (cls);
        }

        private void fill () {
            var now = new DateTime.now_local ();
            var first = new DateTime.local (year, month, 1, 12, 0, 0);
            /* %OB: the month on its own, where that differs ("grudzień", not "grudnia") */
            title.set_markup ("<b>%s</b> %d".printf (Markup.escape_text (first.format ("%OB") ?? ""), year));
            today_button.visible = year != now.get_year () || month != now.get_month ();

            int start = cfg.week_start.clamp (1, 7);   /* 1 = Monday */

            /* weekday names, two letters */
            for (int c = 0; c < 7; c++) {
                var day = Fmt.weekday ((start - 1 + c) % 7);
                var name = day.format ("%a") ?? "";
                weekdays[c].label = name.substring (0, name.index_of_nth_char (int.min (2, name.char_count ())));
                weekdays[c].tooltip_text = day.format ("%A");
            }

            /* six weeks, starting on the week that holds the 1st */
            int lead = (first.get_day_of_week () - start + 7) % 7;
            var cursor = first.add_days (-lead);
            foreach (var l in days) {
                l.label = "%d".printf (cursor.get_day_of_month ());
                set_class (l, "ec-other", cursor.get_month () != month);
                set_class (l, "ec-weekend", cursor.get_day_of_week () >= 6);
                set_class (l, "ec-today", cursor.get_year () == now.get_year ()
                                          && cursor.get_day_of_year () == now.get_day_of_year ());
                /* Translators: a full date in strftime codes: %A weekday, %-d day, %B month, %Y year */
                /* xgettext:no-c-format */
                l.tooltip_text = cursor.format (_("%A, %-d %B %Y"));
                cursor = cursor.add_days (1);
            }
            grid.show_all ();
        }
    }
}
