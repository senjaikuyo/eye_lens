<?php

namespace App\Http\Controllers;

use App\Models\AuditLog;
use App\Models\User;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Str;
use Illuminate\View\View;

class AdminAuthController extends Controller
{
    /**
     * Menampilkan halaman login admin.
     */
    public function showLoginForm(): View|RedirectResponse
    {
        if (Auth::check() && Auth::user()->isAdmin()) {
            return redirect()->route('admin.dashboard');
        }

        return view('Auth.login');
    }

    /**
     * Mencatat aktivitas ke tabel audit_log.
     */
    private function recordAudit(
        Request $request,
        string $who,
        string $what,
        string $object,
        string $result,
        ?int $userId = null
    ): void {
        AuditLog::create([
            'audit_id' => (string) Str::uuid(),
            'user_id' => $userId,
            'who' => $who,
            'what' => $what,
            'event_time' => now(),
            'endpoint' => '/' . $request->path(),
            'object_name' => $object,
            'result' => $result,
            'db_user' => config('database.connections.mysql.username') ?? 'unknown',
            'request_id' => $request->attributes->get('request_id')
                ?? (string) Str::uuid(),
        ]);
    }

    /**
     * Proses login admin.
     */
    public function login(Request $request): RedirectResponse
    {
        $credentials = $request->validate([
            'email' => ['required', 'email'],
            'password' => ['required', 'string'],
        ]);

        $user = User::where('email', $credentials['email'])->first();

        // Login gagal karena email atau password tidak sesuai.
        if (!Auth::attempt($credentials, $request->boolean('remember'))) {
            $this->recordAudit(
                $request,
                $user?->name ?? $credentials['email'],
                'USER_LOGIN_FAILED',
                'Admin Login Page',
                'FAILED',
                $user?->id
            );

            return back()
                ->withErrors([
                    'email' => 'Email atau password salah.',
                ])
                ->withInput($request->only('email'));
        }

        $authenticatedUser = Auth::user();

        // Login berhasil, tetapi akun bukan administrator.
        if (!$authenticatedUser->isAdmin()) {
            $this->recordAudit(
                $request,
                $authenticatedUser->name,
                'USER_LOGIN_FAILED',
                'Admin Login Page',
                'FAILED',
                $authenticatedUser->id
            );

            Auth::logout();

            $request->session()->invalidate();
            $request->session()->regenerateToken();

            return back()
                ->withErrors([
                    'email' => 'Akses ditolak. Akun ini tidak memiliki hak akses administrator.',
                ])
                ->withInput($request->only('email'));
        }

        // Login administrator berhasil.
        $request->session()->regenerate();

        $this->recordAudit(
            $request,
            $authenticatedUser->name,
            'USER_LOGIN_SUCCESS',
            'Admin Dashboard',
            'SUCCESS',
            $authenticatedUser->id
        );

        return redirect()->intended(route('admin.dashboard'));
    }

    /**
     * Proses logout admin.
     */
    public function logout(Request $request): RedirectResponse
    {
        if (Auth::check()) {
            $user = Auth::user();

            $this->recordAudit(
                $request,
                $user->name,
                'USER_LOGOUT',
                'Admin Dashboard',
                'SUCCESS',
                $user->id
            );
        }

        Auth::logout();

        $request->session()->invalidate();
        $request->session()->regenerateToken();

        return redirect()->route('login');
    }
}
