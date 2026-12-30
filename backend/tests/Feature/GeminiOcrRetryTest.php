<?php

namespace Tests\Feature;

use App\Services\GeminiOcrService;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Sleep;
use RuntimeException;
use Tests\TestCase;

class GeminiOcrRetryTest extends TestCase
{
    private const ENDPOINT = 'generativelanguage.googleapis.com/*';

    protected function setUp(): void
    {
        parent::setUp();

        config(['services.gemini.api_key' => 'kunci-tes', 'services.gemini.model' => 'model-tes']);
        Http::preventStrayRequests();
    }

    public function test_busy_model_is_retried_until_it_answers(): void
    {
        Sleep::fake();
        Http::fake([self::ENDPOINT => Http::sequence()
            ->push([], 503)
            ->push([], 503)
            ->push($this->answer('HALO'))]);

        $result = (new GeminiOcrService)->recognize($this->photo());

        $this->assertSame('HALO', $result['text']);
        Http::assertSentCount(3);
        Sleep::assertSequence([Sleep::for(1)->second(), Sleep::for(2)->seconds()]);
    }

    public function test_gives_up_after_three_busy_answers(): void
    {
        Sleep::fake();
        Http::fake([self::ENDPOINT => Http::response([], 503)]);

        try {
            (new GeminiOcrService)->recognize($this->photo());
            $this->fail('Seharusnya gagal.');
        } catch (RuntimeException $e) {
            $this->assertSame('Gemini API gagal: 503', $e->getMessage());
        }

        Http::assertSentCount(3);
    }

    public function test_other_errors_are_not_retried(): void
    {
        Sleep::fake();
        Http::fake([self::ENDPOINT => Http::response([], 429)]);

        try {
            (new GeminiOcrService)->recognize($this->photo());
            $this->fail('Seharusnya gagal.');
        } catch (RuntimeException $e) {
            $this->assertSame('Gemini API gagal: 429', $e->getMessage());
        }

        Http::assertSentCount(1);
        Sleep::assertNeverSlept();
    }

    public function test_slow_busy_answer_is_not_retried(): void
    {
        Sleep::fake();
        $this->freezeTime();
        Http::fake([self::ENDPOINT => function () {
            $this->travel(9)->seconds();

            return Http::response([], 503);
        }]);

        try {
            (new GeminiOcrService)->recognize($this->photo());
            $this->fail('Seharusnya gagal.');
        } catch (RuntimeException $e) {
            $this->assertSame('Gemini API gagal: 503', $e->getMessage());
        }

        Http::assertSentCount(1);
    }

    private function photo(): UploadedFile
    {
        return UploadedFile::fake()->createWithContent('foto.jpg', 'isi-foto');
    }

    /**
     * @return array<string, mixed>
     */
    private function answer(string $text): array
    {
        return ['candidates' => [['content' => ['parts' => [
            ['text' => json_encode([['text' => $text, 'box_2d' => [0, 0, 100, 100]]])],
        ]]]]];
    }
}
