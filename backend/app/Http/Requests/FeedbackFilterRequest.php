<?php

namespace App\Http\Requests;

use Illuminate\Contracts\Validation\ValidationRule;
use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Validation\Rule;

class FeedbackFilterRequest extends FormRequest
{
    /**
     * Determine if the user is authorized to make this request.
     */
    public function authorize(): bool
    {
        return true;
    }

    /**
     * Get the validation rules that apply to the request.
     *
     * @return array<string, ValidationRule|array<mixed>|string>
     */
    public function rules(): array
    {
        return [
            'search' => ['nullable', 'string', 'max:255'],
            'period' => ['nullable', Rule::in(['all', 'today', 'week'])],
            'per_page' => ['nullable', 'integer', 'min:1', 'max:100'],
        ];
    }

    /**
     * Normalize optional filters before validation runs.
     */
    protected function prepareForValidation(): void
    {
        if (is_string($this->input('search'))) {
            $this->merge(['search' => trim($this->string('search')->toString())]);
        }

        if (! $this->has('period')) {
            $this->merge(['period' => 'all']);
        }

        if (! $this->has('per_page')) {
            $this->merge(['per_page' => 10]);
        }
    }

    /**
     * @return array{search: string, period: string, per_page: int}
     */
    public function filters(): array
    {
        $validated = $this->validated();

        return [
            'search' => $validated['search'] ?? '',
            'period' => $validated['period'] ?? 'all',
            'per_page' => (int) ($validated['per_page'] ?? 10),
        ];
    }
}
