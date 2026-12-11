<?php

return [
    /*
    |--------------------------------------------------------------------------
    | API URL
    |--------------------------------------------------------------------------
    |
    | The URL of the API to connect with your application. This value is used
    | by the client to perform operations on the API.
    */
    'url' => env('TRADINGCARDAPI_URL', ''),

    /*
    |--------------------------------------------------------------------------
    | Toggle SSL Verification Mode
    |--------------------------------------------------------------------------
    |
    | Toggle SSL verification mode with a boolean value. This usually won't
    | need to be modified, unless you are working with a local API or any
    | other API instance without a valid SSL certificate.
    */
    'ssl_verify' => (bool) env('TRADINGCARDAPI_SSL_VERIFY', true),

    /*
    |--------------------------------------------------------------------------
    | Trading Card API Key
    |--------------------------------------------------------------------------
    |
    | A portal-issued API key (tc_live_... or tc_test_...) used to read the
    | catalog. It is sent as a bearer token and needs no OAuth round trip.
    | When it is set it is the preferred credential (see 'auth_type' below).
    | Add the key to your environment file so it doesn't get checked into
    | your code repo.
    */
    'api_key' => env('TRADINGCARDAPI_API_KEY', ''),

    /*
    |--------------------------------------------------------------------------
    | Trading Card API Client ID and Secret (OAuth fallback)
    |--------------------------------------------------------------------------
    |
    | OAuth client credentials, used only when no API key is set. They keep
    | catalog reads working through the move to API keys (#524): a deploy
    | that has not been given TRADINGCARDAPI_API_KEY yet still authenticates
    | with the existing client. Keep both in your environment file, never in
    | your code repo.
    */
    'client_id' => env('TRADINGCARDAPI_CLIENT_ID', ''),

    'client_secret' => env('TRADINGCARDAPI_CLIENT_SECRET', ''),

    /*
    |--------------------------------------------------------------------------
    | Authentication Type
    |--------------------------------------------------------------------------
    |
    | Chosen here, never left to the SDK's auto-detection: 'api_key' when
    | TRADINGCARDAPI_API_KEY is non-empty, otherwise 'oauth2' with the client
    | credentials above. When the key and the client pair are both set, the
    | key wins. `php artisan tradingcardapi:auth-mode` prints the mode in use
    | (never the credential), and the container logs it at start.
    */
    'auth_type' => trim((string) env('TRADINGCARDAPI_API_KEY', '')) !== '' ? 'api_key' : 'oauth2',
];
