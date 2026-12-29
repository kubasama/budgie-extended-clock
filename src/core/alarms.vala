// SPDX-License-Identifier: GPL-2.0-or-later

/* Alarms and countdown timers, in ~/.config/budgie-extended-clock/alarms.ini.
 * The panel applet edits them; the service rings them. */

namespace ExtendedClock {

    public enum AlarmKind { ALARM, TIMER }

    public class Alarm : Object {
        /* bit 0 = Monday … bit 6 = Sunday */
        public const int WEEKDAYS = 0x1f;
        public const int WEEKEND = 0x60;
        public const int EVERY_DAY = 0x7f;

        public string id = "";   /* the INI group, not a property */

        public AlarmKind kind { get; set; default = AlarmKind.ALARM; }
        public bool enabled { get; set; default = true; }
        public string label { get; set; default = ""; }

        private int _hour = 7;
        private int _minute = 0;
        public int hour   { get { return _hour; }   set { _hour = value.clamp (0, 23); } }
        public int minute { get { return _minute; } set { _minute = value.clamp (0, 59); } }
        /* repeat on these weekdays; 0 = once, then it switches itself off */
        public int days { get; set; default = 0; }

        /* timers: when it rings (unix time) and how long it was set for */
        public int64 due { get; set; default = 0; }
        public int duration { get; set; default = 0; }

        /* empty = the sound from the settings */
        public string sound { get; set; default = ""; }

        public bool is_timer () { return kind == AlarmKind.TIMER; }
        public bool repeats () { return !is_timer () && days != 0; }

        /* its label, or what it is */
        public string title () { return label != "" ? label : (is_timer () ? _("Timer") : _("Alarm")); }

        public static Alarm new_timer (int seconds, string label) {
            var a = new Alarm ();
            a.kind = AlarmKind.TIMER;
            a.duration = seconds;
            a.due = new DateTime.now_utc ().to_unix () + seconds;
            a.label = label;
            return a;
        }

        /* The first time it rings after `now`, or null when it's off */
        public DateTime? next_after (DateTime now) {
            if (!enabled) return null;
            if (is_timer ()) return new DateTime.from_unix_local (due);
            for (int d = 0; d <= 7; d++) {
                var day = now.add_days (d);
                var t = new DateTime.local (day.get_year (), day.get_month (), day.get_day_of_month (),
                                            hour, minute, 0);
                if (t == null || t.compare (now) <= 0) continue;
                if (days == 0 || (days & (1 << (t.get_day_of_week () - 1))) != 0) return t;
            }
            return null;
        }

        public string time_text (bool use_24h) {
            var t = new DateTime.local (2000, 1, 1, hour, minute, 0);
            return Fmt.time (t, use_24h);
        }

        public static string days_text (int days) {
            switch (days) {
            case 0:         return _("Once");
            case EVERY_DAY: return _("Every day");
            case WEEKDAYS:  return _("Weekdays");
            case WEEKEND:   return _("Weekends");
            }
            string[] names = {};
            for (int i = 0; i < 7; i++)
                if ((days & (1 << i)) != 0) names += Fmt.weekday (i).format ("%a");
            return string.joinv (", ", names);
        }
    }

    public class AlarmStore : SyncedFile {
        private const string PREFIX = "alarm:";
        public HashTable<string, Alarm> alarms = new HashTable<string, Alarm> (str_hash, str_equal);

        private static AlarmStore? instance = null;

        public static AlarmStore get_default () {
            if (instance == null) instance = new AlarmStore ();
            return instance;
        }

        private AlarmStore () {
            setup ("alarms.ini");
        }

        private Alarm adopt (string id, Alarm? a = null) {
            var alarm = a ?? new Alarm ();
            alarm.id = id;
            alarm.notify.connect (edited);
            alarms.insert (id, alarm);
            return alarm;
        }

        protected override void read (KeyFile kf) {
            read_groups<Alarm> (kf, PREFIX, alarms, (id) => adopt (id));
        }

        protected override void write (KeyFile kf) {
            write_groups<Alarm> (kf, PREFIX, alarms);
        }

        public Alarm add (Alarm a) {
            var id = "%08x".printf (Random.next_int ());
            while (alarms.contains (id)) id = "%08x".printf (Random.next_int ());
            adopt (id, a);
            edited ();
            return a;
        }

        public void remove (string id) {
            if (alarms.remove (id)) edited ();
        }

        public Alarm? find (string id) { return alarms.lookup (id); }

        /* everything, soonest first, switched-off alarms last (by time of day) */
        public GenericArray<Alarm> sorted (DateTime now) {
            /* work out each next time once, not once per comparison */
            var next = new HashTable<Alarm, int64?> (direct_hash, direct_equal);
            var list = new GenericArray<Alarm> ();
            alarms.foreach ((id, a) => {
                var t = a.next_after (now);
                if (t != null) next.insert (a, t.to_unix ());
                list.add (a);
            });
            list.sort_with_data ((a, b) => {
                int64? ta = next.lookup (a), tb = next.lookup (b);
                if (ta != null && tb != null) return ta < tb ? -1 : (ta > tb ? 1 : 0);
                if (ta != null) return -1;
                if (tb != null) return 1;
                return (a.hour * 60 + a.minute) - (b.hour * 60 + b.minute);
            });
            return list;
        }

        /* when the soonest alarm or timer rings, or null if none is set */
        public DateTime? next_ring (DateTime now) {
            DateTime? soonest = null;
            alarms.foreach ((id, a) => {
                var t = a.next_after (now);
                if (t != null && (soonest == null || t.compare (soonest) < 0)) soonest = t;
            });
            return soonest;
        }

        public bool any_enabled () {
            return alarms.find ((id, a) => a.enabled) != null;
        }
    }
}
