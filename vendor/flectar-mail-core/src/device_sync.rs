//! Hermes patch: Flectar Mail Sync is cut from this build.
//!
//! Upstream's `src/device_sync/` syncs the app's setup between a user's
//! devices through Flectar's server (`mail-sync.flectar.com` by default) and
//! needs two crates fetched from Flectar's GitHub. Hermes builds neither and
//! never contacts that server. This file replaces the module with what the
//! rest of the core calls, each behaving as upstream's does while sync is off
//! on the device, which in Hermes it always is.
//!
//! On an update, delete upstream's `src/device_sync/` again (Rust refuses to
//! build with both it and this file) and match this file to what the core
//! still calls.

use crate::Core;
use crate::db::repo::synced_sends::{self, CANCELLED, SCHEDULED};
use crate::error::Result;
use crate::models::Settings;

// Only upstream's sync module calls it; named here so it builds without a
// dead-code warning and without touching `oauth/tokens.rs`.
const _: fn(&str) -> bool = crate::oauth::tokens::is_platform_managed;

/// Where sync stands on this device: always off.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub enum DeviceSyncState {
    #[default]
    Off,
}

/// Upstream's sync status, reduced to its state.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct DeviceSyncStatus {
    pub state: DeviceSyncState,
}

/// Progress of adding a device. Never emitted: nothing pairs.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum PairingEvent {}

/// The sync service a [`Core`] holds. Holds nothing.
#[derive(Debug, Default)]
pub(crate) struct Service;

impl Service {
    pub(crate) fn new() -> Self {
        Self
    }

    pub(crate) fn notify_ui_ready(&self) {}
}

/// What this device knows of its sync group: with sync off, no group.
pub(crate) struct GroupView;

/// Cancel the shared send, if any, that the user stopped here as `action`.
/// Upstream's `scheduled::stop` with sync off: the send is cancelled and may
/// still go out from another device, since none hears of it. Hermes never
/// creates shared sends, so this finds none.
pub(crate) fn stop_shared_send(
    conn: &rusqlite::Connection,
    action: i64,
    _group: &GroupView,
    now: i64,
) -> Result<Option<bool>> {
    let Some(send) = synced_sends::by_action(conn, action)?.filter(|send| send.state == SCHEDULED)
    else {
        return Ok(None);
    };
    synced_sends::set_state(conn, &send.sync_id, CANCELLED, None, now)?;
    synced_sends::set_shadow(conn, &send.sync_id, None)?;
    Ok(Some(true))
}

/// App keys saved here are shared only once sync is on: never.
pub(crate) fn note_app_keys_saved(
    _conn: &rusqlite::Connection,
    _previous: &Settings,
    _next: &Settings,
) -> Result<bool> {
    Ok(false)
}

/// Whether a settings change has to reach other devices: there are none.
pub(crate) fn synced_settings_changed(_previous: &Settings, _next: &Settings) -> bool {
    false
}

impl Core {
    /// Upstream's sync loop. With nothing to sync, it ends at once.
    pub(crate) async fn device_sync_loop(&self) {}

    pub(crate) fn sync_device(&self) -> Option<String> {
        None
    }

    pub(crate) async fn group_view(&self) -> GroupView {
        GroupView
    }

    pub(crate) fn shared_send_device(&self) -> Option<String> {
        None
    }

    pub fn device_sync_now(&self) {}

    pub fn device_sync_status(&self) -> DeviceSyncStatus {
        DeviceSyncStatus::default()
    }

    pub(crate) async fn device_sync_leave_for_reset(&self) -> Result<()> {
        Ok(())
    }
}
