//! A SOCKS5 or HTTP proxy for everything Miscord sends (Tor among them),
//! set as the app starts, before any session opens.

use miscord_core::net::{self, Proxy};

use crate::api::client::on_runtime;

/// Sets the proxy for what's made from now on, or takes it away. A bare
/// `host:port` is SOCKS5. An error when it can't be read.
pub fn set_proxy(url: Option<String>) -> anyhow::Result<()> {
    let proxy = url.as_deref().map(Proxy::parse).transpose()?;
    net::set_proxy(proxy);
    Ok(())
}

/// The proxy as it's saved: `socks5h://` or `http://`, or an error saying
/// what's wrong with it.
pub fn read_proxy(url: String) -> anyhow::Result<String> {
    Ok(Proxy::parse(&url)?.url())
}

/// A local HTTP proxy for the app's own requests and the media player,
/// carrying them on through the one set: `http://miscord:<password>@127.0.0.1:<port>`.
/// None without a proxy.
pub async fn proxy_relay() -> anyhow::Result<Option<String>> {
    Ok(on_runtime(net::relay()).await?.map(|r| r.url()))
}

/// Tries [url] by asking [server] which Matrix versions it speaks; how long
/// it took, in milliseconds, or what went wrong.
pub async fn check_proxy(url: String, server: String) -> anyhow::Result<u64> {
    let proxy = Proxy::parse(&url)?;
    let took = on_runtime(async move { net::check(&proxy, &server).await })
        .await
        .map_err(anyhow::Error::msg)?;
    Ok(took.as_millis() as u64)
}

/// Turns data saver on or off for calls' video: the smallest size of
/// others' cameras, and ours sent lighter from the next time it's on.
pub fn set_data_saver(saving: bool) {
    miscord_core::data_saver::set(saving);
}

/// Whether this device's network is metered (mobile data, a hotspot),
/// where the system says; None where it can't (Android asks its own).
pub async fn network_metered() -> Option<bool> {
    on_runtime(miscord_core::data_saver::metered()).await
}
