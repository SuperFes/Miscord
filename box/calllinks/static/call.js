// The guest's side of a call link: asks for a guest token with the link's
// code (after the #, which never reaches a server's logs), then joins the
// call's LiveKit room with LiveKit's own browser SDK.
"use strict";

const $ = (id) => document.getElementById(id);
const code = decodeURIComponent(location.hash.slice(1));
const { Room, RoomEvent, Track } = LivekitClient;
let room = null;

function displayName(p) {
  // Members' names come from their Matrix IDs: @mira:example.org:DEVICE.
  if (p.name) return p.name;
  const m = /^@([^:]+):/.exec(p.identity);
  return m ? m[1] : p.identity;
}

function tileFor(p) {
  let tile = document.querySelector(`[data-id="${CSS.escape(p.identity)}"]`);
  if (!tile) {
    tile = document.createElement("div");
    tile.className = "tile";
    tile.dataset.id = p.identity;
    const initial = document.createElement("span");
    initial.className = "initial";
    initial.textContent = displayName(p).slice(0, 1).toUpperCase();
    const name = document.createElement("span");
    name.className = "name";
    name.textContent = displayName(p);
    tile.append(initial, name);
    $("tiles").append(tile);
  }
  return tile;
}

function render() {
  if (!room) return;
  const everyone = [room.localParticipant, ...room.remoteParticipants.values()];
  const shown = new Set(everyone.map((p) => p.identity));
  for (const t of document.querySelectorAll(".tile")) if (!shown.has(t.dataset.id)) t.remove();
  for (const p of everyone) {
    // Members' listening-only sessions aren't people in the call.
    if (p.identity.endsWith(":listening")) continue;
    const tile = tileFor(p);
    tile.classList.toggle("speaking", p.isSpeaking);
    const video = [...p.videoTrackPublications.values()].find((t) => t.track && !t.isMuted);
    const existing = tile.querySelector("video");
    if (video && !existing) {
      const el = video.track.attach();
      el.muted = true;
      tile.prepend(el);
    } else if (!video && existing) {
      existing.remove();
    }
  }
}

async function join(event) {
  event.preventDefault();
  $("go").disabled = true;
  $("error").textContent = "";
  try {
    const answer = await fetch("../calllinks/join", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ code, name: $("name").value }),
    });
    const body = await answer.json();
    if (!answer.ok) throw new Error(body.error || "That link doesn't work");
    room = new Room({ adaptiveStream: true, dynacast: true });
    room
      .on(RoomEvent.TrackSubscribed, (track) => {
        if (track.kind === Track.Kind.Audio) document.body.append(track.attach());
        render();
      })
      .on(RoomEvent.TrackUnsubscribed, (track) => {
        track.detach().forEach((el) => el.remove());
        render();
      })
      .on(RoomEvent.ParticipantConnected, render)
      .on(RoomEvent.ParticipantDisconnected, render)
      .on(RoomEvent.ActiveSpeakersChanged, render)
      .on(RoomEvent.LocalTrackPublished, render)
      .on(RoomEvent.TrackMuted, render)
      .on(RoomEvent.TrackUnmuted, render)
      .on(RoomEvent.Disconnected, left);
    await room.connect(body.url, body.token);
    await room.localParticipant.setMicrophoneEnabled(true);
    if ($("camera").checked) await room.localParticipant.setCameraEnabled(true);
    $("lobby").hidden = true;
    $("call").hidden = false;
    $("cam").setAttribute("aria-pressed", String($("camera").checked));
    render();
  } catch (e) {
    $("error").textContent = e.message || String(e);
    $("go").disabled = false;
    if (room) room.disconnect();
    room = null;
  }
}

function left() {
  document.querySelectorAll("audio").forEach((el) => el.remove());
  $("tiles").replaceChildren();
  $("call").hidden = true;
  $("lobby").hidden = false;
  $("go").disabled = false;
  $("error").textContent = "You left the call.";
  room = null;
}

$("join").addEventListener("submit", join);
$("mic").addEventListener("click", async () => {
  const on = room.localParticipant.isMicrophoneEnabled;
  await room.localParticipant.setMicrophoneEnabled(!on);
  $("mic").setAttribute("aria-pressed", String(on));
  $("mic").textContent = on ? "Unmute" : "Mute";
});
$("cam").addEventListener("click", async () => {
  const on = room.localParticipant.isCameraEnabled;
  await room.localParticipant.setCameraEnabled(!on);
  $("cam").setAttribute("aria-pressed", String(!on));
  render();
});
$("leave").addEventListener("click", () => room && room.disconnect());
if (!code) {
  $("error").textContent = "This page needs a call link.";
  $("go").disabled = true;
}
