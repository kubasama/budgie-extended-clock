// SPDX-License-Identifier: GPL-2.0-or-later

/* Translations live in po/. The plugins are guests in budgie-panel, which has
 * its own text domain, so every lookup must name ours: _() and C_() do, through
 * the GETTEXT_PACKAGE define in meson.build. For plurals use
 * dngettext (GETTEXT_DOMAIN, ...); plain ngettext () asks the panel's domain. */

namespace ExtendedClock.I18n {

    /* once per process, before the first _() */
    public void init () {
        Intl.bindtextdomain (GETTEXT_DOMAIN, LOCALEDIR);
        Intl.bind_textdomain_codeset (GETTEXT_DOMAIN, "UTF-8");
    }
}
