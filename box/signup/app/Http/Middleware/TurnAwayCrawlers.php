<?php

namespace App\Http\Middleware;

use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

/**
 * AI crawlers and scrapers that name themselves get a 403. robots.txt asks
 * them first; this is for those that don't ask. Ones that pretend to be a
 * browser get through here, and meet the form's checks instead.
 */
class TurnAwayCrawlers
{
    public const AGENTS = [
        'GPTBot', 'ChatGPT-User', 'OAI-SearchBot', 'ClaudeBot', 'Claude-User', 'Claude-SearchBot', 'anthropic-ai',
        'CCBot', 'Google-Extended', 'GoogleOther', 'Applebot-Extended', 'Bytespider', 'Amazonbot', 'meta-externalagent',
        'meta-externalfetcher', 'FacebookBot', 'PerplexityBot', 'Perplexity-User', 'cohere-ai', 'cohere-training-data-crawler',
        'Diffbot', 'ImagesiftBot', 'Omgilibot', 'Timpibot', 'YouBot', 'AI2Bot', 'Ai2Bot-Dolma', 'DuckAssistBot',
        'MistralAI-User', 'PetalBot', 'Scrapy', 'img2dataset', 'Kangaroo Bot', 'PanguBot', 'Sidetrade', 'iaskspider',
        'Brightbot', 'QualifiedBot', 'TikTokSpider', 'VelenPublicWebCrawler', 'webzio-extended', 'wpbot', 'NovaAct',
        'python-requests', 'aiohttp', 'Go-http-client', 'curl/', 'Wget', 'HeadlessChrome', 'PhantomJS',
    ];

    public function handle(Request $request, Closure $next): Response
    {
        $agent = (string) $request->userAgent();
        if ($agent === '' && ! $request->is('up')) {
            return response('Not for robots.', 403);
        }
        foreach (self::AGENTS as $bot) {
            if (stripos($agent, $bot) !== false && ! $request->is('up', 'robots.txt')) {
                return response('Not for robots.', 403);
            }
        }

        return $next($request);
    }
}
