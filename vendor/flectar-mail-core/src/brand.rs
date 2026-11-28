//! Hermes patch: the product identity the core shows to mail servers, message
//! recipients, the browser and the operating system. Upstream spells these
//! inline; Hermes keeps them here so an upstream update touches one file.

/// Human-readable product name (IMAP `ID`, sign-in pages, messages).
pub const PRODUCT_NAME: &str = "Hermes Mail";
/// The `vendor` field of the IMAP `ID` command.
pub const VENDOR: &str = "Hermes";
/// Lowercase slug for file names, thread names, UIDs and MIME boundaries.
pub const SLUG: &str = "hermes-mail";
/// HTTP `User-Agent` for every request the core makes.
pub const USER_AGENT: &str = concat!("Hermes-Mail/", env!("CARGO_PKG_VERSION"));
/// iCalendar `PRODID` for invitations and CalDAV objects.
pub const ICAL_PRODID: &str = "-//Hermes Mail//Hermes Mail Calendar//EN";
/// Domain-like suffix for generated event UIDs.
pub const UID_DOMAIN: &str = "hermes-mail";
/// `User-Agent` for Gmail API requests, which Google asks to carry "gzip".
pub const USER_AGENT_GZIP: &str = concat!("Hermes-Mail/", env!("CARGO_PKG_VERSION"), " (gzip)");
