//! Records and enums that cross into Swift, and their conversions from the
//! core's models. The core's own types stay on the Rust side: their fields
//! change often upstream and many are internal to Flectar's interface.

use flectar_mail_core::error::CoreError;
use flectar_mail_core::events::CoreEvent;
use flectar_mail_core::models;

#[derive(Debug, thiserror::Error, uniffi::Error)]
pub enum HermesError {
    /// `code` is the core's stable error token (`auth`, `imap`, `offline`...).
    #[error("{message}")]
    Core { code: String, message: String },
    #[error("{message}")]
    Internal { message: String },
}

impl From<CoreError> for HermesError {
    fn from(error: CoreError) -> Self {
        HermesError::Core {
            code: error.code().to_owned(),
            message: error.to_string(),
        }
    }
}

#[derive(Debug, Clone, uniffi::Record)]
pub struct Person {
    pub name: Option<String>,
    pub email: String,
}

impl From<models::Address> for Person {
    fn from(a: models::Address) -> Self {
        Person {
            name: a.name,
            email: a.email,
        }
    }
}

impl From<Person> for models::Address {
    fn from(p: Person) -> Self {
        models::Address {
            name: p.name,
            email: p.email,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, uniffi::Enum)]
pub enum MailProvider {
    Imap,
    Gmail,
    Microsoft,
}

impl From<models::Provider> for MailProvider {
    fn from(p: models::Provider) -> Self {
        match p {
            models::Provider::Generic => MailProvider::Imap,
            models::Provider::Gmail => MailProvider::Gmail,
            models::Provider::Microsoft => MailProvider::Microsoft,
        }
    }
}

impl From<MailProvider> for models::Provider {
    fn from(p: MailProvider) -> Self {
        match p {
            MailProvider::Imap => models::Provider::Generic,
            MailProvider::Gmail => models::Provider::Gmail,
            MailProvider::Microsoft => models::Provider::Microsoft,
        }
    }
}

#[derive(Debug, Clone, uniffi::Record)]
pub struct AccountInfo {
    pub id: i64,
    pub email: String,
    pub display_name: Option<String>,
    pub provider: MailProvider,
    pub uses_oauth: bool,
    pub sync_state: String,
    pub sync_error: Option<String>,
}

impl From<models::Account> for AccountInfo {
    fn from(a: models::Account) -> Self {
        AccountInfo {
            id: a.id,
            email: a.email,
            display_name: a.display_name,
            provider: a.provider.into(),
            uses_oauth: matches!(a.auth_kind, models::AuthKind::Oauth2),
            sync_state: a.sync_state,
            sync_error: a.sync_error,
        }
    }
}

/// What the account sheet collects for a password (app-password) account.
#[derive(Clone, uniffi::Record)]
pub struct PasswordAccount {
    pub email: String,
    pub display_name: Option<String>,
    pub username: String,
    pub password: String,
    pub imap_host: String,
    pub imap_port: u16,
    pub smtp_host: String,
    pub smtp_port: u16,
}

impl From<PasswordAccount> for models::AddPasswordAccountArgs {
    fn from(a: PasswordAccount) -> Self {
        models::AddPasswordAccountArgs {
            email: a.email,
            display_name: a.display_name,
            username: a.username,
            password: a.password,
            mail_protocol: models::MailProtocol::Imap,
            jmap_url: String::new(),
            incoming_host: a.imap_host,
            incoming_port: a.imap_port,
            smtp_host: a.smtp_host,
            smtp_port: a.smtp_port,
            smtp_password: None,
            connection: models::MailConnectionSettings::new(
                imap_security(a.imap_port),
                smtp_security(a.smtp_port),
            ),
        }
    }
}

/// The security the old engine's "auto" mode chose: STARTTLS on IMAP's
/// plain port 143, TLS from the first byte otherwise. Never unencrypted.
fn imap_security(port: u16) -> models::ConnectionSecurity {
    if port == 143 {
        models::ConnectionSecurity::Starttls
    } else {
        models::ConnectionSecurity::Tls
    }
}

/// As [`imap_security`] for SMTP: TLS on port 465, STARTTLS otherwise.
fn smtp_security(port: u16) -> models::ConnectionSecurity {
    if port == 465 {
        models::ConnectionSecurity::Tls
    } else {
        models::ConnectionSecurity::Starttls
    }
}

/// Hermes's own OAuth app registrations. Client IDs are not secrets.
#[derive(Debug, Clone, uniffi::Record)]
pub struct OAuthApps {
    pub google_client_id: String,
    pub microsoft_client_id: String,
}

#[derive(Debug, Clone, uniffi::Record)]
pub struct Folder {
    pub id: i64,
    pub account_id: i64,
    pub parent_id: Option<i64>,
    pub name: String,
    /// `inbox`, `sent`, `drafts`, `archive`, `trash`, `spam`, `all`, or none
    /// for a user folder.
    pub role: Option<String>,
    pub selectable: bool,
}

impl From<models::FolderInfo> for Folder {
    fn from(f: models::FolderInfo) -> Self {
        Folder {
            id: f.id,
            account_id: f.account_id,
            parent_id: f.parent_id,
            name: f.display_name,
            role: f.role,
            selectable: f.selectable,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, uniffi::Enum)]
pub enum MailView {
    Inbox,
    Starred,
    Sent,
    Drafts,
    Archive,
    Trash,
    Spam,
    All,
}

impl From<MailView> for models::View {
    fn from(v: MailView) -> Self {
        match v {
            MailView::Inbox => models::View::Inbox,
            MailView::Starred => models::View::Starred,
            MailView::Sent => models::View::Sent,
            MailView::Drafts => models::View::Drafts,
            MailView::Archive => models::View::Done,
            MailView::Trash => models::View::Trash,
            MailView::Spam => models::View::Spam,
            MailView::All => models::View::All,
        }
    }
}

/// Which messages a list shows: a view across all accounts, a view in one
/// account, or one folder.
#[derive(Debug, Clone, uniffi::Enum)]
pub enum Mailbox {
    AllAccounts { view: MailView },
    Account { account_id: i64, view: MailView },
    Folder { folder_id: i64 },
}

#[derive(Debug, Clone, Copy, uniffi::Record)]
pub struct PageCursor {
    pub last_message_at: i64,
    pub thread_id: i64,
}

#[derive(Debug, Clone, uniffi::Record)]
pub struct MessageRow {
    pub thread_id: i64,
    pub account_id: i64,
    pub account_email: String,
    pub subject: String,
    pub snippet: String,
    /// The first participant who is not the account itself.
    pub sender: Person,
    pub date_ms: i64,
    pub message_count: i64,
    pub unread: bool,
    pub starred: bool,
    pub has_attachments: bool,
    pub label_ids: Vec<i64>,
}

impl From<models::ThreadSummary> for MessageRow {
    fn from(t: models::ThreadSummary) -> Self {
        // Local mail has no account address.
        let account_email = t.account_email.unwrap_or_default();
        let sender = pick_sender(&t.participants, &account_email, &t.account_addresses);
        MessageRow {
            thread_id: t.id,
            account_id: t.account_id,
            account_email,
            subject: t.subject,
            snippet: t.snippet,
            sender,
            date_ms: t.last_message_at,
            message_count: t.message_count,
            unread: t.unread_count > 0,
            starred: t.is_starred,
            has_attachments: t.has_attachments,
            label_ids: t.labels,
        }
    }
}

/// The first participant who is not the account or one of its aliases; the
/// first participant in a thread with only yourself.
fn pick_sender(
    participants: &[models::Address],
    account_email: &str,
    aliases: &[String],
) -> Person {
    let own = |email: &str| {
        account_email.eq_ignore_ascii_case(email)
            || aliases.iter().any(|a| a.eq_ignore_ascii_case(email))
    };
    participants
        .iter()
        .find(|p| !own(&p.email))
        .or_else(|| participants.first())
        .cloned()
        .map(Person::from)
        .unwrap_or(Person {
            name: None,
            email: String::new(),
        })
}

#[derive(Debug, Clone, uniffi::Record)]
pub struct MessagePage {
    pub rows: Vec<MessageRow>,
    pub next: Option<PageCursor>,
}

#[derive(Debug, Clone, uniffi::Record)]
pub struct Attachment {
    pub id: i64,
    pub filename: Option<String>,
    pub mime_type: Option<String>,
    pub size: Option<i64>,
    pub inline: bool,
}

#[derive(Debug, Clone, uniffi::Record)]
pub struct MessageBody {
    pub message_id: i64,
    pub thread_id: i64,
    pub account_id: i64,
    pub from: Person,
    pub to: Vec<Person>,
    pub cc: Vec<Person>,
    pub subject: String,
    pub date_ms: i64,
    /// `none` and `fetching` mean the body is still on its way; a
    /// `MailChanged` event for the thread follows when it lands.
    pub body_state: String,
    pub html: Option<String>,
    pub text: Option<String>,
    pub attachments: Vec<Attachment>,
}

impl From<models::MessageDetail> for MessageBody {
    fn from(m: models::MessageDetail) -> Self {
        MessageBody {
            message_id: m.id,
            thread_id: m.thread_id,
            account_id: m.account_id,
            from: m.from.into(),
            to: m.to.into_iter().map(Into::into).collect(),
            cc: m.cc.into_iter().map(Into::into).collect(),
            subject: m.subject,
            date_ms: m.date,
            body_state: m.body_state,
            html: m.html_body,
            text: m.text_body,
            attachments: m
                .attachments
                .into_iter()
                .map(|a| Attachment {
                    id: a.id,
                    filename: a.filename,
                    mime_type: a.mime_type,
                    size: a.size,
                    inline: a.is_inline,
                })
                .collect(),
        }
    }
}

#[derive(Debug, Clone, uniffi::Record)]
pub struct InlineImage {
    pub mime_type: String,
    pub data: Vec<u8>,
}

#[derive(Debug, Clone, uniffi::Record)]
pub struct OutgoingMessage {
    pub account_id: i64,
    pub to: Vec<Person>,
    pub cc: Vec<Person>,
    pub bcc: Vec<Person>,
    pub subject: String,
    pub body_text: String,
    pub body_html: Option<String>,
}

#[derive(Debug, Clone, uniffi::Record)]
pub struct SendReceipt {
    pub action_id: i64,
    pub draft_id: i64,
    pub dispatch_at_ms: i64,
}

#[derive(Debug, Clone, uniffi::Enum)]
pub enum HermesEvent {
    MailChanged {
        thread_ids: Vec<i64>,
    },
    NewMail {
        account_id: i64,
        thread_ids: Vec<i64>,
    },
    AccountState {
        account_id: i64,
        state: String,
        error: Option<String>,
    },
    SyncProgress {
        account_id: i64,
        folder: String,
        phase: String,
        done: u64,
        total: u64,
    },
    SendState {
        action_id: i64,
        state: String,
        error: Option<String>,
    },
    Network {
        online: bool,
    },
}

impl HermesEvent {
    /// Mail events only; calendar, contacts and AI streams stay unmapped
    /// until Hermes shows them.
    pub fn from_core(event: CoreEvent) -> Option<Self> {
        Some(match event {
            CoreEvent::MailUpdated { thread_ids } => HermesEvent::MailChanged { thread_ids },
            CoreEvent::MailNew {
                account_id,
                thread_ids,
            } => HermesEvent::NewMail {
                account_id,
                thread_ids,
            },
            CoreEvent::AccountState {
                account_id,
                sync_state,
                sync_error,
                ..
            } => HermesEvent::AccountState {
                account_id,
                state: sync_state,
                error: sync_error,
            },
            CoreEvent::SyncProgress(p) => HermesEvent::SyncProgress {
                account_id: p.account_id,
                folder: p.folder,
                phase: p.phase,
                done: p.done,
                total: p.total,
            },
            CoreEvent::ActionState {
                action_id,
                state,
                error,
            } => HermesEvent::SendState {
                action_id,
                state,
                error,
            },
            CoreEvent::NetworkState { online } => HermesEvent::Network { online },
            _ => return None,
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn sender_of(participants: &[&str]) -> String {
        let participants: Vec<_> = participants
            .iter()
            .map(|e| models::Address {
                name: None,
                email: (*e).into(),
            })
            .collect();
        pick_sender(
            &participants,
            "me@example.com",
            &["alias@example.com".into()],
        )
        .email
    }

    #[test]
    fn sender_skips_the_account_and_its_aliases() {
        assert_eq!(
            sender_of(&["Me@example.com", "alias@example.com", "ann@x.org"]),
            "ann@x.org"
        );
    }

    #[test]
    fn sender_falls_back_to_the_account_in_a_self_thread() {
        assert_eq!(sender_of(&["me@example.com"]), "me@example.com");
    }
}
