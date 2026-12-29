// SPDX-License-Identifier: GPL-2.0-or-later

/* Ringing pop-ups through the desktop's notification server
 * (org.freedesktop.Notifications, which Budgie provides), with Snooze and
 * Dismiss buttons. Closing one with its ✕ counts as Dismiss.
 *
 * Budgie notes (budgie-desktop src/daemon/notifications):
 *  - pop-ups close after 12 s at most, whatever the urgency, so while the
 *    alarm is still ringing the pop-up is put back (same id, so Raven keeps
 *    one entry, and without the notification sound over the alarm);
 *  - a "default" action makes Budgie also drop the button after it, so
 *    none is sent. */

namespace ExtendedClock {

    public class Notifier : Object {
        private const string NAME = "org.freedesktop.Notifications";
        private const string PATH = "/org/freedesktop/Notifications";
        private const uint32 EXPIRED = 1;
        private const uint32 DISMISSED_BY_USER = 2;

        /* alarm id, "snooze" or "dismiss" */
        public signal void answered (string alarm_id, string action);

        private class Shown {
            public uint32 id = 0;
            public string summary;
            public string body;
            public int snooze;
        }

        private DBusConnection? conn = null;
        private HashTable<string, Shown> shown = new HashTable<string, Shown> (str_hash, str_equal);
        private HashTable<uint32?, string> by_note = new HashTable<uint32?, string> (int_hash, int_equal);
        /* notifications we're closing ourselves, so their Closed signal isn't a Dismiss */
        private GenericSet<uint32?> closing = new GenericSet<uint32?> (int_hash, int_equal);

        public Notifier () {
            Bus.get.begin (BusType.SESSION, null, (o, res) => {
                try {
                    conn = Bus.get.end (res);
                } catch (Error e) {
                    warning ("no session bus for notifications: %s", e.message);
                    return;
                }
                conn.signal_subscribe (NAME, NAME, "ActionInvoked", PATH, null, DBusSignalFlags.NONE,
                    (c, sender, path, iface, sig, args) => {
                        uint32 id; string key;
                        args.get ("(us)", out id, out key);
                        var alarm = by_note.lookup (id);
                        if (alarm != null && (key == "snooze" || key == "dismiss")) answered (alarm, key);
                    });
                conn.signal_subscribe (NAME, NAME, "NotificationClosed", PATH, null, DBusSignalFlags.NONE,
                    (c, sender, path, iface, sig, args) => {
                        uint32 id, reason;
                        args.get ("(uu)", out id, out reason);
                        if (closing.remove (id)) return;
                        var alarm = by_note.lookup (id);
                        if (alarm == null) return;
                        if (reason == DISMISSED_BY_USER) {
                            answered (alarm, "dismiss");
                        } else if (reason == EXPIRED) {
                            /* still ringing: put it back */
                            Timeout.add (400, () => {
                                if (shown.contains (alarm)) send (alarm, true);
                                return Source.REMOVE;
                            });
                        }
                    });
            });
        }

        public void show (string alarm_id, string summary, string body, int snooze_minutes) {
            var s = shown.lookup (alarm_id);
            if (s == null) {
                s = new Shown ();
                shown.insert (alarm_id, s);
            }
            s.summary = summary;
            s.body = body;
            s.snooze = snooze_minutes;
            send (alarm_id, false);
        }

        private void send (string alarm_id, bool again) {
            var s = shown.lookup (alarm_id);
            if (conn == null || s == null) return;
            var actions = new VariantBuilder (new VariantType ("as"));
            foreach (var a in new string[] { "snooze", _("Snooze %d min").printf (s.snooze), "dismiss", _("Dismiss") })
                actions.add ("s", a);
            var hints = new VariantBuilder (new VariantType ("a{sv}"));
            hints.add ("{sv}", "urgency", new Variant.byte (2));
            hints.add ("{sv}", "category", new Variant.string ("alarm"));
            hints.add ("{sv}", "desktop-entry", new Variant.string (APP_ID));
            /* the alarm itself is the sound; don't add a notification ping */
            hints.add ("{sv}", "suppress-sound", new Variant.boolean (true));
            var args = new Variant ("(susssasa{sv}i)", "Extended Clock", s.id, "alarm-symbolic",
                                    s.summary, s.body, actions, hints, 0);
            conn.call.begin (NAME, PATH, NAME, "Notify", args, new VariantType ("(u)"),
                             DBusCallFlags.NONE, 5000, null, (o, res) => {
                try {
                    uint32 id;
                    conn.call.end (res).get ("(u)", out id);
                    if (!shown.contains (alarm_id) || shown.lookup (alarm_id) != s) {
                        /* stopped while this was on its way */
                        close_id (id);
                        return;
                    }
                    if (s.id != 0 && s.id != id) by_note.remove (s.id);
                    s.id = id;
                    by_note.insert (id, alarm_id);
                } catch (Error e) {
                    warning ("could not show notification: %s", e.message);
                }
            });
        }

        private void close_id (uint32 id) {
            closing.add (id);
            conn.call.begin (NAME, PATH, NAME, "CloseNotification", new Variant ("(u)", id), null,
                             DBusCallFlags.NONE, 5000, null);
        }

        /* the alarm stopped ringing (snoozed, dismissed, or from the menu) */
        public void close (string alarm_id) {
            var s = shown.lookup (alarm_id);
            if (s == null) return;
            shown.remove (alarm_id);
            if (s.id == 0 || conn == null) return;
            by_note.remove (s.id);
            close_id (s.id);
        }
    }
}
