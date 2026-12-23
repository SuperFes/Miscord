<script>
    import Layout from '../components/Layout.svelte';
    import Platforms from '../components/Platforms.svelte';
    import Shot from '../components/Shot.svelte';
    import Loop from '../components/Loop.svelte';

    let { domain, releases, rulesUrl, latest = null, discord = false } = $props();

    function when(iso) {
        return iso ? new Date(iso).toLocaleDateString(undefined, { month: 'long', day: 'numeric', year: 'numeric' }) : '';
    }

    const showcase = [
        {
            title: 'Reactions with a bit more bang',
            text: 'Make a reaction super and it bursts across everyone\'s screen. Do it again and it levels up first. Confetti, fireworks and the rest come with a slash.',
            video: { src: '/shots/super-reaction.mp4', poster: '/shots/super-reaction.jpg', width: 620, height: 380, label: 'A reaction made super, levelling up and bursting' },
        },
        {
            title: 'Make it look like yours',
            text: 'Dozens of themes, light and dark, with your own accent colour, corner style, text size and app icon.',
            video: { src: '/shots/themes.mp4', poster: '/shots/themes.jpg', width: 960, height: 600, label: 'Miscord in several of its themes' },
        },
        {
            title: 'Calls that just work',
            text: 'Voice and video in DMs and voice channels, screen sharing, noise suppression, push to talk and a soundboard. Friends without an account can join from a link.',
            shot: { src: '/shots/call_dm_desktop.webp', width: 1100, height: 640, alt: 'A video call between two people' },
        },
        {
            title: 'Profiles with some personality',
            text: 'Banners, colours, roles and effects, and a different look in each server if you like.',
            shot: { src: '/shots/profile_desktop.webp', width: 1440, height: 900, alt: 'A profile card with a banner and roles' },
        },
        {
            title: 'Plans, not just chat',
            text: 'Server events with a calendar, RSVPs and reminders, repeating weekly or monthly, so game night actually happens.',
            shot: { src: '/shots/events_desktop.webp', width: 1440, height: 900, alt: 'A server\'s upcoming events' },
        },
    ];

    const phones = [
        { src: '/shots/home_phone.webp', alt: 'A channel on a phone', caption: 'Channels on a phone' },
        { src: '/shots/home_phone_dms.webp', alt: 'Direct messages on a phone', caption: 'Direct messages' },
        { src: '/shots/emoji_panel_phone.webp', alt: 'The emoji panel on a phone', caption: 'Emoji where the keyboard goes' },
    ];

    const more = [
        ['Servers and channels', 'Categories, private channels, roles and permissions, invites, a server guide, AutoMod and a join gate.'],
        ['Messages that do more', 'Replies, threads, polls, voice messages, GIFs and stickers, custom emoji, pins, reminders and messages sent later.'],
        ['End-to-end encrypted', 'Private channels and DMs are encrypted, with device verification, recovery keys and sign-in by scanning a code.'],
        ['Notifications that behave', 'Do Not Disturb, quiet hours, per-channel levels, and on Android, push without Google.'],
        ['More than one account', 'Each with its own notifications, and a tap to switch between them.'],
        ['Works with all of Matrix', 'Talk to people on Element, FluffyChat, Cinny or any other Matrix app, and sign in to any of them with this account.'],
    ];

    const faq = $derived([
        ['What is Matrix?', 'An open chat network, like email for messaging: lots of servers run by different people, all talking to each other, and lots of apps to use it with. Miscord is one of those apps, and ' + domain + ' is one of those servers.'],
        ['I already have a Matrix account. Can I use Miscord?', 'Yes. Miscord signs in to any Matrix server, so you don\'t need an account here to use the app. You need one here to have an address on ' + domain + '.'],
        ['How do I get an invite?', 'Ask someone who\'s already here. They\'ll give you a code, or a link with the code in it.'],
        ['What does it cost?', 'Nothing. Miscord is free and open source, with no ads and no tracking.'],
        ['Who can read my messages?', 'Private channels and DMs are end-to-end encrypted: only the people in them can read them, not the server. Public community channels aren\'t, so anyone who joins can read them.'],
        ...(discord ? [['Can I bring my Discord server?', 'Yes. Once you\'re in, Miscord walks you through bringing a Discord server over, with its channels, roles, emoji and recent messages, and both sides keep talking while people move.']] : []),
    ]);
</script>

<svelte:head><title>Miscord on {domain}</title></svelte:head>

<Layout {domain} {rulesUrl}>
    {#snippet nav()}
        <nav aria-label="Main" class="nav">
            <a class="link" href="#look">Take a look</a>
            <a class="link" href="#get">Get the app</a>
            <a class="link" href="/changelog">What's new</a>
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

        <div class="stage">
            <div class="desktop cut">
                <Shot src="/shots/home_desktop.webp" width={1440} height={900} alt="Miscord on a computer: a server's channels, a conversation and its members" eager />
            </div>
            <div class="phone">
                <Shot src="/shots/home_phone.webp" width={400} height={860} alt="Miscord on a phone" eager />
            </div>
        </div>
    </section>

    {#if latest}
        <section class="wrap">
            <a class="news cut" href={`/changelog#v${latest.version}`}>
                <span class="tag">New in {latest.version}</span>
                <span class="news-text">{latest.summary || 'See what changed.'}</span>
                <span class="news-more">Release notes
                    <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M5 12h14M13 6l6 6-6 6" /></svg>
                </span>
            </a>
        </section>
    {/if}

    <section id="look" class="wrap showcase" aria-label="Take a look">
        {#each showcase as item, i}
            <div class="row" class:flip={i % 2 === 1}>
                <div class="media cut">
                    {#if item.video}
                        <Loop {...item.video} />
                    {:else}
                        <Shot {...item.shot} />
                    {/if}
                </div>
                <div class="words">
                    <h2>{item.title}</h2>
                    <p class="muted">{item.text}</p>
                </div>
            </div>
        {/each}
    </section>

    <section class="wrap phones" aria-labelledby="phones-h">
        <h2 id="phones-h" class="section-h">Just as good on your phone</h2>
        <p class="muted section-p">Android and iPhone, with the same servers, DMs and calls, and notifications you can reply to.</p>
        <div class="phone-row">
            {#each phones as p}
                <figure>
                    <div class="phone-frame"><Shot src={p.src} alt={p.alt} width={400} height={860} /></div>
                    <figcaption class="muted">{p.caption}</figcaption>
                </figure>
            {/each}
        </div>
    </section>

    <section class="wrap more" aria-labelledby="more-h">
        <h2 id="more-h" class="section-h">And everything else you'd expect</h2>
        <div class="grid">
            {#each more as [title, text]}
                <div class="panel cut item">
                    <h3>{title}</h3>
                    <p class="muted">{text}</p>
                </div>
            {/each}
        </div>
    </section>

    <section id="get" class="wrap get" aria-labelledby="get-h">
        <h2 id="get-h" class="section-h">Get Miscord</h2>
        <p class="muted section-p">
            Free, and the same account on all of them.{#if latest}{' '}The latest is <a href={`/changelog#v${latest.version}`}>{latest.version}</a>{latest.date ? `, from ${when(latest.date)}` : ''}.{/if}
        </p>
        <Platforms {releases} downloads={latest?.downloads ?? {}} />
    </section>

    <section class="wrap faq" aria-labelledby="faq-h">
        <h2 id="faq-h" class="section-h">Questions</h2>
        <div class="faq-list">
            {#each faq as [q, a]}
                <details class="panel">
                    <summary>{q}</summary>
                    <p class="muted">{a}</p>
                </details>
            {/each}
        </div>
    </section>

    <section class="wrap end">
        <div class="end-box cut">
            <h2>Got an invite?</h2>
            <p class="muted">It takes a minute, and then you're in.</p>
            <a class="btn primary big" href="/signup">Make your account</a>
        </div>
    </section>
</Layout>

<style>
    .nav { display: flex; align-items: center; gap: 8px; }
    .link { color: var(--muted); text-decoration: none; font-weight: 500; padding: 10px 12px; min-height: 44px; display: inline-flex; align-items: center; }
    .link:hover { color: var(--text); }
    @media (max-width: 640px) { .link { display: none; } }

    .hero { display: flex; flex-wrap: wrap; gap: 56px; align-items: center; padding-block: 72px 56px; }
    @media (max-width: 600px) { .hero { padding-block: 40px 40px; gap: 36px; } }
    .pitch { flex: 1 1 400px; min-width: 0; display: flex; flex-direction: column; gap: 22px; }
    .badge { align-self: flex-start; display: inline-flex; align-items: center; gap: 8px; padding: 6px 12px; background: var(--sidebar); border: 1px solid var(--border); color: var(--muted); font-size: 14px; font-weight: 500; }
    .dot { width: 8px; height: 8px; border-radius: 50%; background: var(--online); }
    h1 { margin: 0; font-size: clamp(36px, 5vw, 60px); line-height: 1.05; font-weight: 800; letter-spacing: -0.03em; }
    .lede { margin: 0; color: var(--muted); font-size: 18px; max-width: 520px; }
    .actions { display: flex; flex-wrap: wrap; gap: 12px; margin-top: 6px; }
    .small { margin: 0; font-size: 14px; }

    /* The app on a computer, with the phone in front of it. */
    .stage { flex: 1 1 520px; min-width: 0; position: relative; padding: 0 0 48px 0; }
    .desktop { --cut: 22px; border: 1px solid var(--border); background: var(--chat); overflow: hidden; }
    .phone { position: absolute; right: -8px; bottom: 0; width: 26%; min-width: 110px; border: 6px solid #000; border-radius: 22px; overflow: hidden; box-shadow: 0 18px 50px rgba(0, 0, 0, 0.55); background: #000; }
    @media (max-width: 600px) { .stage { padding-bottom: 32px; } .phone { right: 0; width: 30%; border-width: 4px; border-radius: 16px; } }

    .news { --cut: 14px; display: flex; flex-wrap: wrap; align-items: center; gap: 10px 16px; padding: 16px 20px; background: var(--sidebar); border: 1px solid var(--border); text-decoration: none; color: var(--text); margin-bottom: 72px; transition: background-color 120ms ease; }
    .news:hover { background: var(--chat); color: var(--text); }
    .tag { background: var(--accent); color: var(--on-accent); font-size: 13px; font-weight: 700; padding: 4px 10px; white-space: nowrap; }
    .news-text { flex: 1 1 300px; min-width: 0; color: var(--muted); }
    .news-more { display: inline-flex; align-items: center; gap: 6px; font-weight: 600; white-space: nowrap; }

    .showcase { display: flex; flex-direction: column; gap: 88px; padding-bottom: 96px; }
    @media (max-width: 600px) { .showcase { gap: 56px; padding-bottom: 64px; } }
    .row { display: flex; flex-wrap: wrap; align-items: center; gap: 32px 56px; }
    .row.flip { flex-direction: row-reverse; }
    .media { --cut: 18px; flex: 3 1 440px; min-width: 0; border: 1px solid var(--border); overflow: hidden; background: var(--chat); }
    .words { flex: 2 1 280px; min-width: 0; display: flex; flex-direction: column; gap: 10px; }
    .words h2 { margin: 0; font-size: clamp(24px, 3vw, 34px); font-weight: 800; letter-spacing: -0.02em; line-height: 1.15; }
    .words p { margin: 0; font-size: 17px; }

    .section-h { margin: 0 0 8px; font-size: clamp(26px, 3.2vw, 36px); font-weight: 800; letter-spacing: -0.02em; line-height: 1.15; }
    .section-p { margin: 0 0 28px; font-size: 17px; max-width: 640px; }

    .phones { padding-bottom: 96px; }
    .phone-row { display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); gap: clamp(12px, 3vw, 40px); max-width: 900px; }
    figure { margin: 0; display: flex; flex-direction: column; gap: 12px; }
    .phone-frame { border: 6px solid #000; border-radius: 26px; overflow: hidden; background: #000; }
    @media (max-width: 600px) { .phone-frame { border-width: 3px; border-radius: 14px; } }
    figcaption { text-align: center; font-size: 14px; }

    .more { padding-bottom: 96px; }
    .grid { display: grid; grid-template-columns: repeat(auto-fit, minmax(270px, 1fr)); gap: 16px; margin-top: 24px; }
    .item { --cut: 16px; padding: 22px 24px; display: flex; flex-direction: column; gap: 8px; }
    .item h3 { margin: 0; font-size: 17px; font-weight: 700; }
    .item p { margin: 0; }

    .get { padding-bottom: 96px; }

    .faq { padding-bottom: 96px; }
    .faq-list { display: flex; flex-direction: column; gap: 10px; max-width: 820px; margin-top: 24px; }
    details { padding: 0; }
    summary { cursor: pointer; padding: 16px 20px; font-weight: 600; list-style: none; display: flex; justify-content: space-between; gap: 16px; min-height: 44px; }
    summary::-webkit-details-marker { display: none; }
    summary::after { content: '+'; color: var(--muted); font-size: 22px; line-height: 1; }
    details[open] summary::after { content: '−'; }
    details p { margin: 0; padding: 0 20px 18px; }

    .end { padding-bottom: 88px; }
    .end-box { --cut: 22px; background: var(--sidebar); border: 1px solid var(--border); padding: clamp(28px, 6vw, 56px); display: flex; flex-direction: column; align-items: center; text-align: center; gap: 12px; }
    .end-box h2 { margin: 0; font-size: clamp(26px, 3.2vw, 36px); font-weight: 800; letter-spacing: -0.02em; }
    .end-box p { margin: 0 0 8px; font-size: 17px; }
</style>
