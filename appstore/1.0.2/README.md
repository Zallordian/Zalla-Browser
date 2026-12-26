# App Store listing for 1.0.2

These files are the en-US What's New text and iPhone screenshots for Zalla 1.0.2.

Start the Codemagic workflow **Zalla App Store listing** (`zalla-asc-listing`) by hand. It uses the existing App Store Connect API key integration named `Codemagic`. It does not need an Apple ID browser login.

The workflow:

- creates iOS version 1.0.2 if it is missing
- leaves the live 1.0.1 version unchanged
- sets only en-US What's New from `metadata/en-US/release_notes.txt`
- replaces the 6.9-inch (`APP_IPHONE_67`, 1290x2796) and 6.5-inch (`APP_IPHONE_65`, 1284x2778) screenshot sets, in filename order 01 to 08, and keeps the current screenshots in place until the new images have finished processing
- attaches the newest VALID build for version 1.0.2, or APP_STORE_BUILD when that override is set
- logs the current age rating declaration
- never submits for review, never releases, and never changes pricing, in-app purchases, or age ratings

Screenshot folders follow the App Store Connect display-type names. `APP_IPHONE_67` is Apple's current 6.9-inch / Dynamic Island large slot. `APP_IPHONE_65` is the 6.5-inch / Face ID large slot.
