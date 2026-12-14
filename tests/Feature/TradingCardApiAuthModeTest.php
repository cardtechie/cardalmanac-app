<?php

namespace Tests\Feature;

use CardTechie\TradingCardApiSdk\TradingCardApi;
use Tests\TestCase;

/**
 * Auth selection for the move to portal API keys (#524).
 *
 * Merging to main deploys, and the deploy may not have the key secret yet, so
 * the app has to keep working on OAuth client credentials until it does. These
 * tests load config/tradingcardapi.php under each environment and build the real
 * SDK client from it, so they cover the config's choice and the SDK honouring it.
 */
class TradingCardApiAuthModeTest extends TestCase
{
    private const VARS = ['TRADINGCARDAPI_API_KEY', 'TRADINGCARDAPI_CLIENT_ID', 'TRADINGCARDAPI_CLIENT_SECRET'];

    /** @var array<string, array{env: mixed, server: mixed, putenv: string|false}> */
    private array $saved = [];

    protected function setUp(): void
    {
        parent::setUp();

        foreach (self::VARS as $var) {
            $this->saved[$var] = [
                'env' => $_ENV[$var] ?? null,
                'server' => $_SERVER[$var] ?? null,
                'putenv' => getenv($var),
            ];
        }
    }

    protected function tearDown(): void
    {
        foreach ($this->saved as $var => $old) {
            $this->restore($var, $old);
        }
        $this->saved = [];

        parent::tearDown();
    }

    /**
     * @param  array{env: mixed, server: mixed, putenv: string|false}  $old
     */
    private function restore(string $var, array $old): void
    {
        if ($old['env'] === null) {
            unset($_ENV[$var]);
        } else {
            $_ENV[$var] = $old['env'];
        }
        if ($old['server'] === null) {
            unset($_SERVER[$var]);
        } else {
            $_SERVER[$var] = $old['server'];
        }
        putenv($old['putenv'] === false ? $var : "{$var}={$old['putenv']}");
    }

    private function setEnv(string $var, string $value): void
    {
        $_ENV[$var] = $value;
        $_SERVER[$var] = $value;
        putenv("{$var}={$value}");
    }

    /**
     * Load the app's config file under the given environment and install it the
     * way the framework would, on top of the SDK package's own defaults.
     *
     * @return array<string, mixed>
     */
    private function loadConfig(string $apiKey, string $clientId, string $clientSecret): array
    {
        $this->setEnv('TRADINGCARDAPI_API_KEY', $apiKey);
        $this->setEnv('TRADINGCARDAPI_CLIENT_ID', $clientId);
        $this->setEnv('TRADINGCARDAPI_CLIENT_SECRET', $clientSecret);

        $loaded = require config_path('tradingcardapi.php');
        config()->set('tradingcardapi', array_merge((array) config('tradingcardapi'), $loaded));

        return $loaded;
    }

    public function test_key_only_uses_the_api_key(): void
    {
        $config = $this->loadConfig('tc_test_key', '', '');

        $this->assertSame('api_key', $config['auth_type']);
        $this->assertSame('api_key', (new TradingCardApi())->getAuthType());
    }

    public function test_client_pair_only_falls_back_to_oauth(): void
    {
        $config = $this->loadConfig('', 'client-id', 'client-secret');

        $this->assertSame('oauth2', $config['auth_type']);
        $this->assertSame('client-id', $config['client_id']);
        $this->assertSame('client-secret', $config['client_secret']);
        $this->assertSame('oauth2', (new TradingCardApi())->getAuthType());
    }

    public function test_key_wins_when_both_are_set(): void
    {
        $config = $this->loadConfig('tc_test_key', 'client-id', 'client-secret');

        $this->assertSame('api_key', $config['auth_type']);
        $this->assertSame('api_key', (new TradingCardApi())->getAuthType());
    }

    public function test_a_blank_key_does_not_select_api_key_mode(): void
    {
        $config = $this->loadConfig('   ', 'client-id', 'client-secret');

        $this->assertSame('oauth2', $config['auth_type']);
    }

    public function test_auth_mode_command_prints_the_mode_without_credentials(): void
    {
        $this->loadConfig('tc_test_supersecretkey', 'client-id', 'client-secret-value');

        $this->artisan('tradingcardapi:auth-mode')
            ->expectsOutput('Trading Card API auth mode: api_key (api key set, oauth client set)')
            ->doesntExpectOutputToContain('tc_test_supersecretkey')
            ->doesntExpectOutputToContain('client-secret-value')
            ->assertSuccessful();
    }

    public function test_auth_mode_command_reports_oauth_fallback(): void
    {
        $this->loadConfig('', 'client-id', 'client-secret');

        $this->artisan('tradingcardapi:auth-mode')
            ->expectsOutput('Trading Card API auth mode: oauth2 (api key not set, oauth client set)')
            ->assertSuccessful();
    }

    public function test_auth_mode_command_warns_when_no_credential_is_configured(): void
    {
        $this->loadConfig('', '', '');

        $this->artisan('tradingcardapi:auth-mode')
            ->expectsOutput('Trading Card API auth mode: oauth2 (api key not set, oauth client not set)')
            ->expectsOutputToContain('no API key and no OAuth client credentials are configured')
            ->assertSuccessful();
    }
}
