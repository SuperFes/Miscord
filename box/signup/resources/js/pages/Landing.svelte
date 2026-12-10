<script>
    import Layout from '../components/Layout.svelte';
    import Platforms from '../components/Platforms.svelte';

    let { domain, releases, rulesUrl } = $props();
</script>

<svelte:head><title>Miscord on {domain}</title></svelte:head>

<Layout {domain} {rulesUrl}>
    {#snippet nav()}
        <nav aria-label="Main" class="nav">
            <a class="link" href="#get">Get the app</a>
            <a class="btn primary" href="/signup">Sign up</a>
        </nav>
    {/snippet}

    <section class="wrap hero">
        <div class="pitch">
            <div class="badge"><span class="dot"></span>Invite-only for now</div>
            <h1>A place for your people to hang out.</h1>
            <p class="lede">Servers, channels, voice and video, with roles and all the trimmings. Built on Matrix, so your account is yours and works with any Matrix app.</p>
            <div class="actions">
                <a class="btn primary big" href="/signup">
                    I have an invite
                    <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M5 12h14M13 6l6 6-6 6" /></svg>
                </a>
                <a class="btn big" href="#get">Get the app</a>
            </div>
            <p class="muted small">No invite yet? Ask someone who's already here for one.</p>
        </div>

        <div class="window cut" role="img" aria-label="Miscord's window: a server rail, a channel list and a chat">
            <div class="rail" aria-hidden="true">
                <div class="srv on">N</div>
                <div class="sep"></div>
                <div class="srv">G</div>
                <div class="srv">B</div>
                <div class="srv add">+</div>
            </div>
            <div class="channels" aria-hidden="true">
                <div class="server-name">Night Owls</div>
                <div class="cat">Text</div>
                <div class="ch here"># general</div>
                <div class="ch"># clips</div>
                <div class="ch"># announcements</div>
                <div class="cat">Voice</div>
                <div class="ch voice">
                    <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M11 5 6 9H2v6h4l5 4V5z" /><path d="M15.5 8.5a5 5 0 0 1 0 7" /></svg>
                    Lounge
                </div>
                <div class="who"><span class="av speaking" style="background:#E36BD9"></span>Sam</div>
                <div class="who"><span class="av" style="background:#4FD8B8"></span>Riley</div>
            </div>
            <div class="chat" aria-hidden="true">
                <div class="topic"># general</div>
                <div class="messages">
                    {#each [
                        ['Alex', '#F0B232', '9:41 PM', 'patch notes are pinned in #announcements'],
                        ['Sam', '#E36BD9', '9:43 PM', 'voice in ten? bringing the new maps'],
                        ['Riley', '#4FD8B8', '9:44 PM', 'already in the Lounge, saving you a seat'],
                    ] as [who, colour, time, text]}
                        <div class="msg">
                            <span class="av big" style="background:{colour}"></span>
                            <div><div class="name" style="color:{colour}">{who} <span class="time">{time}</span></div><div>{text}</div></div>
                        </div>
                    {/each}
                </div>
                <div class="composer">Message #general</div>
            </div>
        </div>
    </section>

    <section class="wrap features" aria-label="What Miscord does">
        <div class="panel cut feature">
            <svg width="28" height="28" viewBox="0 0 24 24" fill="none" stroke="var(--accent)" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="3" y="3" width="7" height="7" rx="2" /><rect x="14" y="3" width="7" height="7" rx="2" /><rect x="3" y="14" width="7" height="7" rx="2" /><path d="M14 17.5h7M17.5 14v7" /></svg>
            <h2>Servers, channels and roles</h2>
            <p class="muted">Set a server up your way: categories, text and voice channels, and roles with colours that decide who can do what.</p>
        </div>
        <div class="panel cut feature">
            <svg width="28" height="28" viewBox="0 0 24 24" fill="none" stroke="var(--accent)" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="2" y="6" width="14" height="12" rx="2" /><path d="m16 10 6-3v10l-6-3" /></svg>
            <h2>Voice, video and screens</h2>
            <p class="muted">Drop into a voice channel, turn your camera on or share your screen. Calls keep going with your phone locked.</p>
        </div>
        <div class="panel cut feature">
            <svg width="28" height="28" viewBox="0 0 24 24" fill="none" stroke="var(--accent)" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="4" y="10" width="16" height="11" rx="2" /><path d="M8 10V7a4 4 0 0 1 8 0v3" /></svg>
            <h2>Yours to keep</h2>
            <p class="muted">Private channels are end-to-end encrypted, and your account works with any Matrix app, not just ours.</p>
        </div>
    </section>

    <section id="get" class="wrap get" aria-labelledby="get-h">
        <h2 id="get-h">Get Miscord</h2>
        <p class="muted">Free, and the same account on all of them.</p>
        <Platforms {releases} />
    </section>
</Layout>

<style>
    .nav { display: flex; align-items: center; gap: 8px; }
    .link { color: var(--muted); text-decoration: none; font-weight: 500; padding: 10px 12px; min-height: 44px; display: inline-flex; align-items: center; }
    .link:hover { color: var(--text); }
    @media (max-width: 420px) { .link { display: none; } }

    .hero { display: flex; flex-wrap: wrap; gap: 56px; align-items: center; padding-block: 72px 64px; }
    @media (max-width: 600px) { .hero { padding-block: 40px 48px; gap: 40px; } }
    .pitch { flex: 1 1 420px; min-width: 0; display: flex; flex-direction: column; gap: 22px; }
    .badge { align-self: flex-start; display: inline-flex; align-items: center; gap: 8px; padding: 6px 12px; background: var(--sidebar); border: 1px solid var(--border); color: var(--muted); font-size: 14px; font-weight: 500; }
    .dot { width: 8px; height: 8px; border-radius: 50%; background: var(--online); }
    h1 { margin: 0; font-size: clamp(36px, 5.2vw, 60px); line-height: 1.05; font-weight: 800; letter-spacing: -0.03em; }
    .lede { margin: 0; color: var(--muted); font-size: 18px; max-width: 520px; }
    .actions { display: flex; flex-wrap: wrap; gap: 12px; margin-top: 6px; }
    .small { margin: 0; font-size: 14px; }

    .window { --cut: 22px; flex: 1 1 440px; min-width: 0; height: 380px; display: flex; background: var(--chat); border: 1px solid var(--border); overflow: hidden; font-size: 14px; }
    .rail { flex: 0 0 64px; background: var(--rail); display: flex; flex-direction: column; align-items: center; gap: 10px; padding-top: 14px; }
    .srv { width: 42px; height: 42px; border-radius: 50%; background: var(--elevated); color: var(--muted); font-weight: 700; font-size: 16px; display: flex; align-items: center; justify-content: center; }
    .srv.on { border-radius: 14px; background: var(--accent); color: var(--on-accent); }
    .srv.add { color: var(--online); font-size: 24px; font-weight: 400; }
    .sep { width: 26px; height: 2px; background: var(--border); }
    .channels { flex: 0 0 172px; background: var(--sidebar); padding: 14px 10px; display: flex; flex-direction: column; gap: 4px; overflow: hidden; white-space: nowrap; }
    @media (max-width: 560px) { .channels { display: none; } }
    .server-name { font-weight: 700; padding: 0 8px 10px; border-bottom: 1px solid var(--border); margin-bottom: 8px; }
    .cat { color: var(--muted); font-size: 11px; font-weight: 700; letter-spacing: 0.06em; text-transform: uppercase; padding: 8px 8px 2px; }
    .ch { padding: 5px 8px; color: var(--muted); display: flex; align-items: center; gap: 6px; }
    .ch.here { background: var(--elevated); color: var(--text); }
    .who { padding: 2px 8px 2px 28px; color: var(--muted); display: flex; align-items: center; gap: 6px; }
    .av { width: 18px; height: 18px; border-radius: 50%; flex: 0 0 auto; }
    .av.speaking { box-shadow: 0 0 0 2px var(--online); }
    .av.big { width: 36px; height: 36px; }
    .chat { flex: 1 1 auto; min-width: 0; display: flex; flex-direction: column; }
    .topic { padding: 14px 18px; border-bottom: 1px solid var(--border); font-weight: 700; font-size: 15px; }
    .messages { flex: 1; padding: 16px 18px; display: flex; flex-direction: column; justify-content: flex-end; gap: 16px; }
    .msg { display: flex; gap: 12px; }
    .name { font-weight: 600; }
    .time { color: var(--muted); font-weight: 400; font-size: 12px; }
    .composer { margin: 0 18px 16px; padding: 12px 14px; background: var(--panel); color: var(--muted); white-space: nowrap; overflow: hidden; }

    .features { display: grid; grid-template-columns: repeat(auto-fit, minmax(260px, 1fr)); gap: 16px; padding-bottom: 64px; }
    .feature { --cut: 16px; padding: 24px; display: flex; flex-direction: column; gap: 10px; }
    .feature h2 { margin: 0; font-size: 18px; font-weight: 700; }
    .feature p { margin: 0; }

    .get { padding-bottom: 72px; }
    .get h2 { margin: 0 0 6px; font-size: 26px; font-weight: 800; letter-spacing: -0.02em; }
    .get > p { margin: 0 0 20px; }
</style>
