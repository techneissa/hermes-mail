//! The Swift-facing surface of the mail core.
//!
//! The core runs on a Hermes-owned Tokio runtime. Every exported async call
//! spawns its work there and awaits the join handle, so Swift's executor never
//! needs a Tokio context of its own.

mod keychain;
mod types;

use std::future::Future;
use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use flectar_mail_core::config::Paths;
use flectar_mail_core::error::Result as CoreResult;
use flectar_mail_core::models;
use flectar_mail_core::{Core, ThreadPageRequest};

pub use types::*;

uniffi::setup_scaffolding!();

/// Inline images larger than this are not served to the reader.
const MAX_INLINE_IMAGE_BYTES: u64 = 16 * 1024 * 1024;

/// Implemented in Swift. Called from Rust worker threads.
#[uniffi::export(with_foreign)]
pub trait HostCallbacks: Send + Sync {
    fn on_event(&self, event: HermesEvent);
    /// Open an OAuth sign-in page in the user's browser.
    fn open_url(&self, url: String) -> bool;
}

fn runtime() -> &'static tokio::runtime::Runtime {
    static RT: OnceLock<tokio::runtime::Runtime> = OnceLock::new();
    RT.get_or_init(|| {
        tokio::runtime::Builder::new_multi_thread()
            .worker_threads(4)
            .thread_name("hermes-core")
            .enable_all()
            .build()
            .expect("tokio runtime")
    })
}

async fn on_runtime<T, F>(work: F) -> Result<T, HermesError>
where
    T: Send + 'static,
    F: Future<Output = CoreResult<T>> + Send + 'static,
{
    runtime()
        .spawn(work)
        .await
        .map_err(|e| HermesError::Internal {
            message: format!("core task failed: {e}"),
        })?
        .map_err(Into::into)
}

fn init_logging() {
    static ONCE: OnceLock<()> = OnceLock::new();
    ONCE.get_or_init(|| {
        let filter = tracing_subscriber::EnvFilter::try_from_env("HERMES_LOG")
            .unwrap_or_else(|_| tracing_subscriber::EnvFilter::new("warn"));
        let _ = tracing_subscriber::fmt()
            .with_env_filter(filter)
            .with_writer(std::io::stderr)
            .try_init();
    });
}

#[derive(uniffi::Object)]
pub struct HermesCore {
    core: Core,
    host: Arc<dyn HostCallbacks>,
}

#[uniffi::export]
impl HermesCore {
    /// Open (or create) the mail store under `data_dir`/`cache_dir`, keep
    /// secrets in the Keychain under `keychain_service`, and start syncing
    /// every saved account.
    #[uniffi::constructor]
    pub async fn start(
        data_dir: String,
        cache_dir: String,
        keychain_service: String,
        host: Arc<dyn HostCallbacks>,
    ) -> Result<Arc<Self>, HermesError> {
        init_logging();
        let paths = Paths::new(PathBuf::from(data_dir), PathBuf::from(cache_dir));
        let store = Arc::new(keychain::KeychainStore::new(keychain_service));
        let core = on_runtime(Core::start_mail_ui_with_credentials(paths, store)).await?;
        // There is no intro screen to wait for; let account workers start.
        core.notify_ui_ready();
        let me = Arc::new(HermesCore { core, host });
        me.forward_events();
        Ok(me)
    }

    pub async fn list_accounts(&self) -> Result<Vec<AccountInfo>, HermesError> {
        let core = self.core.clone();
        let accounts = on_runtime(async move { core.list_accounts().await }).await?;
        Ok(accounts.into_iter().map(Into::into).collect())
    }

    /// Log in to IMAP and SMTP with the given settings, then save the account
    /// and start syncing it. The password goes straight to the Keychain.
    pub async fn add_password_account(
        &self,
        account: PasswordAccount,
    ) -> Result<AccountInfo, HermesError> {
        let core = self.core.clone();
        let args: models::AddPasswordAccountArgs = account.into();
        let added = on_runtime(async move { core.add_account_password(args).await }).await?;
        Ok(added.into())
    }

    /// Register Hermes's own OAuth apps. Empty strings clear a registration.
    pub async fn set_oauth_apps(
        &self,
        google_client_id: String,
        google_client_secret: String,
        microsoft_client_id: String,
    ) -> Result<(), HermesError> {
        let core = self.core.clone();
        on_runtime(async move {
            core.set_oauth_apps(
                Some((google_client_id, google_client_secret)),
                Some(microsoft_client_id),
            )
            .await
            .map(|_| ())
        })
        .await
    }

    /// The OAuth client IDs set with `set_oauth_apps` (empty when unset).
    pub async fn oauth_apps(&self) -> Result<OAuthApps, HermesError> {
        let core = self.core.clone();
        let settings = on_runtime(async move { core.get_settings().await }).await?;
        Ok(OAuthApps {
            google_client_id: settings.google_client_id,
            microsoft_client_id: settings.ms_client_id,
        })
    }

    /// Run the browser sign-in for Gmail or Microsoft and add the account.
    pub async fn add_oauth_account(
        &self,
        provider: MailProvider,
    ) -> Result<AccountInfo, HermesError> {
        let core = self.core.clone();
        let host = self.host.clone();
        let added = on_runtime(async move {
            core.start_oauth(provider.into(), move |url| {
                if host.open_url(url) {
                    Ok(())
                } else {
                    Err("could not open the browser".into())
                }
            })
            .await
        })
        .await?;
        Ok(added.into())
    }

    pub fn cancel_oauth(&self) {
        self.core.cancel_oauth();
    }

    pub async fn list_folders(
        &self,
        account_id: Option<i64>,
    ) -> Result<Vec<Folder>, HermesError> {
        let core = self.core.clone();
        let folders = on_runtime(async move { core.list_folders(account_id).await }).await?;
        Ok(folders.into_iter().map(Into::into).collect())
    }

    /// One page of conversations, newest first. Pass the previous page's
    /// `next` cursor to continue; `None` starts at the top.
    pub async fn list_messages(
        &self,
        mailbox: Mailbox,
        cursor: Option<PageCursor>,
        limit: u32,
    ) -> Result<MessagePage, HermesError> {
        let core = self.core.clone();
        let (view, account_id, folder_id) = match mailbox {
            Mailbox::AllAccounts { view } => (view.into(), None, None),
            Mailbox::Account { account_id, view } => (view.into(), Some(account_id), None),
            Mailbox::Folder { folder_id } => (models::View::All, None, Some(folder_id)),
        };
        let page = ThreadPageRequest {
            cursor: cursor.map(|c| models::ThreadCursor {
                last_message_at: c.last_message_at,
                thread_id: c.thread_id,
            }),
            limit: i64::from(limit),
            order: models::ListOrder::NewestFirst,
        };
        let page = on_runtime(async move {
            core.list_threads(view, None, account_id, None, folder_id, page)
                .await
        })
        .await?;
        Ok(MessagePage {
            rows: page.threads.into_iter().map(Into::into).collect(),
            next: page.next_cursor.map(|c| PageCursor {
                last_message_at: c.last_message_at,
                thread_id: c.thread_id,
            }),
        })
    }

    /// The newest message of a conversation. A body not yet downloaded is
    /// requested and arrives with a `MailChanged` event for the thread.
    pub async fn fetch_message(&self, thread_id: i64) -> Result<MessageBody, HermesError> {
        let core = self.core.clone();
        let body = on_runtime(async move { core.get_latest_thread_body(thread_id).await }).await?;
        Ok(body.into())
    }

    /// Bytes of a `cid:` image the core did not inline, from the local cache
    /// (downloading the part if needed). `None` if the message has no such
    /// image.
    pub async fn inline_image(
        &self,
        message_id: i64,
        content_id: String,
    ) -> Result<Option<InlineImage>, HermesError> {
        let core = self.core.clone();
        on_runtime(async move {
            let wanted = flectar_mail_core::mime::normalize_cid(&content_id);
            let found = core
                .db
                .read(move |conn| {
                    let mut stmt = conn.prepare(
                        "SELECT id, content_id, mime_type FROM attachments
                         WHERE message_id = ?1 AND content_id IS NOT NULL",
                    )?;
                    let rows = stmt
                        .query_map([message_id], |r| {
                            Ok((
                                r.get::<_, i64>(0)?,
                                r.get::<_, String>(1)?,
                                r.get::<_, Option<String>>(2)?,
                            ))
                        })?
                        .collect::<rusqlite::Result<Vec<_>>>()?;
                    Ok(rows.into_iter().find(|(_, cid, _)| {
                        flectar_mail_core::mime::normalize_cid(cid) == wanted
                    }))
                })
                .await?;
            let Some((attachment_id, _, mime)) = found else {
                return Ok(None);
            };
            let mime = mime.unwrap_or_else(|| "application/octet-stream".into());
            if !mime.starts_with("image/") {
                return Ok(None);
            }
            let path = core.get_attachment(attachment_id).await?;
            if tokio::fs::metadata(&path).await?.len() > MAX_INLINE_IMAGE_BYTES {
                return Ok(None);
            }
            let data = tokio::fs::read(&path).await?;
            Ok(Some(InlineImage {
                mime_type: mime,
                data,
            }))
        })
        .await
    }

    /// Save the message as a draft and queue it to send now.
    pub async fn send(&self, message: OutgoingMessage) -> Result<SendReceipt, HermesError> {
        let core = self.core.clone();
        let receipt = on_runtime(async move {
            let draft_id = core
                .save_draft(models::SaveDraftArgs {
                    draft_id: None,
                    account_id: message.account_id,
                    from: None,
                    to: message.to.into_iter().map(Into::into).collect(),
                    cc: message.cc.into_iter().map(Into::into).collect(),
                    bcc: message.bcc.into_iter().map(Into::into).collect(),
                    subject: message.subject,
                    body_text: message.body_text,
                    body_html: message.body_html,
                    mode: "new".into(),
                    in_reply_to_message_id: None,
                    in_reply_to_header: None,
                    attachments: Vec::new(),
                    request_read_receipt: false,
                    importance: models::Importance::Normal,
                })
                .await?;
            core.queue_send(models::QueueSendArgs {
                draft_id,
                send_at: Some(models::now_ms()),
                remind_at: None,
            })
            .await
        })
        .await?;
        Ok(SendReceipt {
            action_id: receipt.action_id,
            draft_id: receipt.draft_id,
            dispatch_at_ms: receipt.dispatch_at,
        })
    }

    pub async fn sync_now(&self, account_id: Option<i64>) -> Result<(), HermesError> {
        let core = self.core.clone();
        on_runtime(async move {
            core.sync_accounts(account_id.as_ref().map(std::slice::from_ref))
                .await
        })
        .await
    }
}

impl HermesCore {
    fn forward_events(&self) {
        let mut events = self.core.bus.subscribe();
        let host = self.host.clone();
        runtime().spawn(async move {
            use tokio::sync::broadcast::error::RecvError;
            loop {
                match events.recv().await {
                    Ok(event) => {
                        if let Some(event) = HermesEvent::from_core(event) {
                            host.on_event(event);
                        }
                    }
                    // A slow host missed events; tell it to reload everything.
                    Err(RecvError::Lagged(_)) => host.on_event(HermesEvent::MailChanged {
                        thread_ids: Vec::new(),
                    }),
                    Err(RecvError::Closed) => break,
                }
            }
        });
    }
}
