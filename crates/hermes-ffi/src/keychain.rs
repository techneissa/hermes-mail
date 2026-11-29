//! Account secrets in the Apple Keychain under Hermes's own service name.
//!
//! The core's built-in desktop store files secrets under upstream's service
//! name; Hermes injects this store instead so no upstream identifier reaches
//! the user's Keychain.

use flectar_mail_core::accounts::credentials::{CredentialStore, Slot};
use flectar_mail_core::error::{CoreError, Result};

/// The slots an account's secrets live in, as upstream's keyring store
/// deletes them, less the two Flectar Mail Sync slots this build never
/// writes. CalDAV connection passwords are deleted with their connections.
const SLOTS: [Slot; 11] = [
    Slot::Password,
    Slot::RefreshToken,
    Slot::AccessToken,
    Slot::OAuthClientId,
    Slot::OAuthClientSecret,
    Slot::OAuthBundle,
    Slot::AiApiKey,
    Slot::AccountCaldavPassword,
    Slot::CarddavPassword,
    Slot::ProxyPassword,
    Slot::SmtpPassword,
];

pub struct KeychainStore {
    service: String,
}

impl KeychainStore {
    pub fn new(service: impl Into<String>) -> Self {
        Self {
            service: service.into(),
        }
    }

    fn entry(&self, account_id: i64, slot: Slot) -> Result<keyring::Entry> {
        keyring::Entry::new(&self.service, &format!("{account_id}:{}", slot.key())).map_err(map_err)
    }
}

fn map_err(error: keyring::Error) -> CoreError {
    match error {
        keyring::Error::NoEntry => CoreError::missing_credential(),
        keyring::Error::PlatformFailure(_) | keyring::Error::NoStorageAccess(_) => {
            CoreError::CredentialStoreUnavailable(
                "the Keychain is locked or denied access; unlock it and try again".into(),
            )
        }
        other => CoreError::Keyring(other.to_string()),
    }
}

impl CredentialStore for KeychainStore {
    fn store(&self, account_id: i64, slot: Slot, secret: &str) -> Result<()> {
        self.entry(account_id, slot)?
            .set_password(secret)
            .map_err(map_err)
    }

    fn load(&self, account_id: i64, slot: Slot) -> Result<String> {
        self.entry(account_id, slot)?
            .get_password()
            .map_err(map_err)
    }

    fn delete(&self, account_id: i64, slot: Slot) -> Result<()> {
        match self.entry(account_id, slot)?.delete_credential() {
            Ok(()) | Err(keyring::Error::NoEntry) => Ok(()),
            Err(error) => Err(map_err(error)),
        }
    }

    fn delete_all(&self, account_id: i64) -> Result<()> {
        for slot in SLOTS {
            self.delete(account_id, slot)?;
        }
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn absent_secret_reads_as_missing_credential() {
        let store = KeychainStore::new(format!("hermes-test-{}", std::process::id()));
        let error = store.load(1, Slot::Password).unwrap_err();
        assert!(error.is_missing_credential(), "{error:?}");
    }
}
