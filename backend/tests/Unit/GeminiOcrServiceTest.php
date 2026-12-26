<?php

namespace Tests\Unit;

use App\Services\GeminiOcrService;
use PHPUnit\Framework\TestCase;

class GeminiOcrServiceTest extends TestCase
{
    public function test_parse_json_lines_with_boxes(): void
    {
        $result = GeminiOcrService::parseResult(json_encode([
            ['text' => '15', 'box_2d' => [520, 344, 644, 620]],
            ['text' => 'MCDERMOTT', 'box_2d' => [805, 358, 830, 603]],
        ]));

        $this->assertSame("15\nMCDERMOTT", $result['text']);
        $this->assertSame([520, 344, 644, 620], $result['lines'][0]['box']);
        $this->assertSame('MCDERMOTT', $result['lines'][1]['text']);
    }

    public function test_invalid_box_keeps_text_without_box(): void
    {
        $result = GeminiOcrService::parseResult(json_encode([
            ['text' => 'Di luar rentang', 'box_2d' => [-5, 0, 100, 100]],
            ['text' => 'Terbalik', 'box_2d' => [500, 100, 400, 200]],
            ['text' => 'Bukan angka', 'box_2d' => ['a', 0, 100, 100]],
            ['text' => 'Tanpa kotak'],
        ]));

        $this->assertCount(4, $result['lines']);
        foreach ($result['lines'] as $line) {
            $this->assertNull($line['box']);
        }
        $this->assertSame(
            "Di luar rentang\nTerbalik\nBukan angka\nTanpa kotak",
            $result['text']
        );
    }

    public function test_label_field_is_accepted_as_text(): void
    {
        $result = GeminiOcrService::parseResult(json_encode([
            ['label' => 'MCDERMOTT', 'box_2d' => [805, 358, 830, 603]],
        ]));

        $this->assertSame('MCDERMOTT', $result['text']);
        $this->assertSame([805, 358, 830, 603], $result['lines'][0]['box']);
    }

    public function test_broken_json_falls_back_to_plain_text(): void
    {
        $result = GeminiOcrService::parseResult("Baris satu\nBaris dua");

        $this->assertSame("Baris satu\nBaris dua", $result['text']);
        $this->assertCount(2, $result['lines']);
        $this->assertNull($result['lines'][0]['box']);
        $this->assertNull($result['lines'][1]['box']);
    }
}
