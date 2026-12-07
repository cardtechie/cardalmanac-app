<?php

namespace App\Console\Commands;

use CardTechie\TradingCardApiSdk\TradingCardApi;
use Illuminate\Console\Command;

/**
 * Print which credential the Trading Card API client authenticates with (#524).
 *
 * Catalog reads move from OAuth client credentials to a portal-issued API key,
 * with OAuth kept as the fallback until the key is set everywhere. The mode is
 * chosen from configuration, so after a deploy nothing visible says which one is
 * live. The container entrypoint runs this command at start, which puts one line
 * in the container log for a post-deploy check to read.
 *
 * It prints the mode and whether each credential is present, never a credential.
 */
class ShowTradingCardApiAuthMode extends Command
{
    /**
     * @var string
     */
    protected $signature = 'tradingcardapi:auth-mode';

    /**
     * @var string
     */
    protected $description = 'Print the Trading Card API auth mode in use (api_key or oauth2), without credentials';

    public function handle(): int
    {
        // Ask the client the app actually resolves, so this reports the SDK's
        // own decision rather than a second reading of the configuration.
        $mode = app(TradingCardApi::class)->getAuthType();

        $hasKey = $this->present('tradingcardapi.api_key');
        $hasClient = $this->present('tradingcardapi.client_id') && $this->present('tradingcardapi.client_secret');

        $this->line(sprintf(
            'Trading Card API auth mode: %s (api key %s, oauth client %s)',
            $mode,
            $hasKey ? 'set' : 'not set',
            $hasClient ? 'set' : 'not set'
        ));

        if ($mode === 'oauth2' && ! $hasClient) {
            $this->warn('Trading Card API: no API key and no OAuth client credentials are configured; catalog reads will fail.');
        }

        return self::SUCCESS;
    }

    private function present(string $key): bool
    {
        return trim((string) config($key, '')) !== '';
    }
}
