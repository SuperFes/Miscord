//! Pure, network-free model for Miscord.
//!
//! Matrix spaces are a loose graph of rooms. This crate turns snapshots of that
//! graph into the strict `Server → Category → Channel` tree the UI renders, and
//! compiles Discord-style named roles into Matrix power levels.

pub mod members;
pub mod order;
pub mod roles;
pub mod spaces;
