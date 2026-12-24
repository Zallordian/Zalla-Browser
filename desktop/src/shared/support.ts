/** Plain-language limits shown in Settings. Keep this honest. */

export const extensionSupport = {
  summary: 'You can load an unpacked extension folder, or a CRX file you already have. Zalla does not open the Chrome Web Store, and it does not download extensions for you.',
  works: [
    'Toolbar buttons and their popups',
    'Content scripts that change a page',
    'Right-click menu items added by an extension',
    'Local storage, and a common set of tabs, windows, runtime, and cookie calls'
  ],
  missing: [
    'Most Manifest V3 background features, including alarms, identity sign-in, and tab capture',
    'Network watching. Zalla uses that hook for its own ad and tracker blocking, so an extension cannot also see every request',
    'Private windows. Extensions stay off there',
    'Anything that depends on an API from the missing list. The extension can still be installed and simply do nothing useful'
  ]
}

export const blockingSupport =
  'Known ad and tracker requests are blocked with the EasyList and EasyPrivacy lists. Some empty boxes can remain on the page. This is not a VPN, and the site you are visiting can still see your IP address.'
