<?php

namespace Tests;

use Illuminate\Foundation\Testing\TestCase as BaseTestCase;

abstract class TestCase extends BaseTestCase
{
    use CreatesApplication;

    protected function setUp(): void
    {
        parent::setUp();

        // Feature tests render full Blade layouts, which call mix() for the
        // compiled CSS/JS. public/mix-manifest.json is a webpack build artifact
        // (gitignored), so without this every page-rendering test depends on
        // `npm run dev` having been run first and fails with a 500 on a clean
        // checkout or in CI. The assertions are about the server response, not
        // the asset hashes.
        $this->withoutMix();
    }
}
