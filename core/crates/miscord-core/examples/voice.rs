//! Joins a room's call from the terminal with the default microphone and
//! speakers, to try Miscord's calls against Element Call before the app
//! has buttons for them.
//!
//!     MISCORD_PASSWORD=… cargo run -p miscord-core --example voice -- \
//!         https://matrix-client.matrix.org @you:matrix.org '!room:matrix.org'
//!
//! Signs in as a new device (kept in the temp folder between runs), joins,
//! shows the microphone's level and who's in the call, and leaves on
//! Ctrl-C. Set MISCORD_INPUT / MISCORD_OUTPUT to a device ID to pick one;
//! `--devices` lists them.

use std::time::Duration;

use miscord_core::Session;
use miscord_core::audio::InputSettings;
use miscord_core::calls::{self, Call};

#[tokio::main]
async fn main() -> Result<(), Box<dyn std::error::Error>> {
    tracing_subscriber::fmt()
        .with_env_filter(std::env::var("RUST_LOG").unwrap_or_else(|_| "warn".into()))
        .init();
    let args: Vec<String> = std::env::args().skip(1).collect();
    if args.first().map(String::as_str) == Some("--devices") {
        let devices = miscord_core::audio_devices::devices()?;
        println!("Inputs:");
        for d in &devices.inputs {
            let star = if devices.default_input.as_ref() == Some(&d.id) {
                "*"
            } else {
                " "
            };
            println!(" {star} {}  ({})", d.id, d.name);
        }
        println!("Outputs:");
        for d in &devices.outputs {
            let star = if devices.default_output.as_ref() == Some(&d.id) {
                "*"
            } else {
                " "
            };
            println!(" {star} {}  ({})", d.id, d.name);
        }
        return Ok(());
    }
    let [homeserver, user, room_id] = &args[..] else {
        eprintln!("usage: voice <homeserver> <@user:server> <!room:server>   (password in MISCORD_PASSWORD)");
        eprintln!("       voice --devices");
        std::process::exit(2);
    };
    let password = std::env::var("MISCORD_PASSWORD").map_err(|_| "set MISCORD_PASSWORD")?;
    let dir = std::env::temp_dir().join(format!(
        "miscord-voice-{}",
        user.trim_start_matches('@').replace(':', "_")
    ));
    std::fs::create_dir_all(&dir)?;
    let localpart = user.trim_start_matches('@').split(':').next().unwrap_or(user);
    let (session, _) = Session::login(&dir, homeserver, localpart, &password, None).await?;
    let session = std::sync::Arc::new(session);
    let syncing = session.clone();
    tokio::spawn(async move { syncing.sync(|_| {}).await });

    let id = <&matrix_sdk::ruma::RoomId>::try_from(room_id.as_str())?;
    println!("Waiting for the room to sync…");
    let room = loop {
        if let Some(room) = session.client().get_room(id) {
            break room;
        }
        tokio::time::sleep(Duration::from_millis(300)).await;
    };
    let call = Call::join(&room).await?;
    println!("In the call{}.", if call.encrypted() { ", encrypted" } else { "" });
    let input = std::env::var("MISCORD_INPUT").ok();
    let output = std::env::var("MISCORD_OUTPUT").ok();
    let audio = call
        .start_audio(input.as_deref(), output.as_deref(), InputSettings::default())
        .await?;
    println!("Ctrl-C to leave.");

    let mut tick = tokio::time::interval(Duration::from_millis(250));
    loop {
        tokio::select! {
            _ = tokio::signal::ctrl_c() => break,
            _ = tick.tick() => {
                let level = *audio.level.borrow();
                let bars = ((level.dbfs + 60.0).max(0.0) / 2.0) as usize;
                let members = calls::members(&room).await.len();
                print!("\r{:<30} {:>6.1} dBFS {}  {} in the call   ",
                    "#".repeat(bars.min(30)), level.dbfs, if level.speaking { "speaking" } else { "        " }, members);
                use std::io::Write;
                let _ = std::io::stdout().flush();
            }
        }
    }
    println!("\nLeaving.");
    drop(audio);
    call.leave().await?;
    Ok(())
}
