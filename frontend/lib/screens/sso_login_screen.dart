import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/state/verivoice_providers.dart';
import '../core/theme/verivoice_theme.dart';

class SsoLoginScreen extends ConsumerStatefulWidget {
  const SsoLoginScreen({super.key});

  @override
  ConsumerState<SsoLoginScreen> createState() => _SsoLoginScreenState();
}

class _SsoLoginScreenState extends ConsumerState<SsoLoginScreen> {
  final TextEditingController _emailCtrl = TextEditingController();
  final TextEditingController _signupNameCtrl = TextEditingController();
  final TextEditingController _signupEmailCtrl = TextEditingController();
  String _signupRole = 'PM';
  bool _isSignUpMode = false;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _signupNameCtrl.dispose();
    _signupEmailCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(verivoiceProvider);
    final notifier = ref.read(verivoiceProvider.notifier);

    return Scaffold(
      backgroundColor: VeriVoiceColors.surface,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Container(
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                color: VeriVoiceColors.surfaceLowest,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: VeriVoiceColors.outlineVariant.withValues(alpha: 0.5),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 20,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: VeriVoiceColors.primaryContainer,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.graphic_eq,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'VeriVoice',
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w700,
                                color: VeriVoiceColors.onSurface,
                              ),
                            ),
                            Text(
                              'Enterprise Knowledge & Decision Agent',
                              style: TextStyle(
                                fontSize: 12,
                                color: VeriVoiceColors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  // Segmented Mode Switcher: SSO vs Sign Up
                  Container(
                    decoration: BoxDecoration(
                      color: VeriVoiceColors.surfaceLow,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: VeriVoiceColors.outlineVariant.withValues(alpha: 0.6),
                      ),
                    ),
                    padding: const EdgeInsets.all(3),
                    child: Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () {
                              setState(() {
                                _isSignUpMode = false;
                              });
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 9),
                              decoration: BoxDecoration(
                                color: !_isSignUpMode
                                    ? VeriVoiceColors.surfaceLowest
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(8),
                                boxShadow: !_isSignUpMode
                                    ? [
                                        BoxShadow(
                                          color: Colors.black.withValues(alpha: 0.05),
                                          blurRadius: 4,
                                          offset: const Offset(0, 2),
                                        ),
                                      ]
                                    : null,
                              ),
                              child: Center(
                                child: Text(
                                  'Corporate SSO',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: !_isSignUpMode
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: !_isSignUpMode
                                        ? VeriVoiceColors.primaryContainer
                                        : VeriVoiceColors.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () {
                              setState(() {
                                _isSignUpMode = true;
                              });
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 9),
                              decoration: BoxDecoration(
                                color: _isSignUpMode
                                    ? VeriVoiceColors.surfaceLowest
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(8),
                                boxShadow: _isSignUpMode
                                    ? [
                                        BoxShadow(
                                          color: Colors.black.withValues(alpha: 0.05),
                                          blurRadius: 4,
                                          offset: const Offset(0, 2),
                                        ),
                                      ]
                                    : null,
                              ),
                              child: Center(
                                child: Text(
                                  'Sign Up (Personal / Any)',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: _isSignUpMode
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: _isSignUpMode
                                        ? VeriVoiceColors.primaryContainer
                                        : VeriVoiceColors.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  if (!_isSignUpMode) ...[
                    const Text(
                      'Corporate SSO Sign-In',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: VeriVoiceColors.onSurface,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'VeriVoice inherits your Gemini Enterprise RBAC across Jira, GitHub, and Email. Select a corporate SSO identity or enter your work email.',
                      style: TextStyle(
                        fontSize: 13,
                        color: VeriVoiceColors.onSurfaceVariant,
                      ),
                    ),
                  ] else ...[
                    const Text(
                      'Create Your Account',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: VeriVoiceColors.onSurface,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Personal email IDs (Gmail, Yahoo, Outlook, etc.) or individual work emails are welcome. Immediate sandbox workspace access included.',
                      style: TextStyle(
                        fontSize: 13,
                        color: VeriVoiceColors.onSurfaceVariant,
                      ),
                    ),
                  ],
                  if (state.errorBanner != null) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: VeriVoiceColors.errorContainer,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.lock_outline,
                              color: VeriVoiceColors.onErrorContainer, size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              state.errorBanner!,
                              style: const TextStyle(
                                fontSize: 12,
                                color: VeriVoiceColors.onErrorContainer,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  if (!_isSignUpMode) ...[
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _emailCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Corporate Email (OIDC / SAML)',
                              hintText: 'maya.lin@acme-fintech.io',
                            ),
                            onSubmitted: (val) {
                              if (val.trim().isNotEmpty) {
                                notifier.signInWithSso(email: val.trim());
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        FilledButton(
                          onPressed: state.loading
                              ? null
                              : () {
                                  if (_emailCtrl.text.trim().isNotEmpty) {
                                    notifier.signInWithSso(
                                        email: _emailCtrl.text.trim());
                                  }
                                },
                          child: state.loading
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2, color: Colors.white),
                                )
                              : const Text('Sign In'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    const Text(
                      'OR CONTINUE WITH PROVISIONED SSO PERSONA',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                        color: VeriVoiceColors.outline,
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (state.personas.isEmpty)
                      Row(
                        children: [
                          const Text(
                            'Loading corporate identities...',
                            style: TextStyle(fontSize: 12),
                          ),
                          const Spacer(),
                          TextButton(
                            onPressed: () => notifier.loadPersonas(),
                            child: const Text('Retry'),
                          ),
                        ],
                      )
                    else
                      Column(
                        children: [
                          for (final p in state.personas)
                            Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              child: Material(
                                color: VeriVoiceColors.surfaceLow,
                                borderRadius: BorderRadius.circular(10),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(10),
                                  onTap: state.loading
                                      ? null
                                      : () => notifier.signInWithSso(
                                            userId: p.userId,
                                          ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 14, vertical: 12),
                                    child: Row(
                                      children: [
                                        CircleAvatar(
                                          radius: 18,
                                          backgroundColor:
                                              VeriVoiceColors.primaryContainer,
                                          child: Text(
                                            p.name.substring(0, 1),
                                            style: const TextStyle(
                                                color: Colors.white,
                                                fontWeight: FontWeight.w700),
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                '${p.name} • ${p.title}',
                                                style: const TextStyle(
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w600,
                                                  color: VeriVoiceColors.onSurface,
                                                ),
                                              ),
                                              Text(
                                                p.email,
                                                style: monoCodeStyle.copyWith(
                                                  fontSize: 11,
                                                  color: VeriVoiceColors
                                                      .onSurfaceVariant,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 8, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: VeriVoiceColors.primaryFixed,
                                            borderRadius:
                                                BorderRadius.circular(999),
                                          ),
                                          child: Text(
                                            p.role,
                                            style: const TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: VeriVoiceColors.onPrimaryFixed,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                  ] else ...[
                    // Sign-Up Form
                    TextField(
                      controller: _signupNameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Full Name',
                        hintText: 'e.g. Sahibgun Singh',
                        prefixIcon: Icon(Icons.person_outline, size: 20),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _signupEmailCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Personal or Work Email',
                        hintText: 'sahibguns@gmail.com',
                        prefixIcon: Icon(Icons.email_outlined, size: 20),
                      ),
                      keyboardType: TextInputType.emailAddress,
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: _signupRole,
                      decoration: const InputDecoration(
                        labelText: 'Role / Persona',
                        prefixIcon: Icon(Icons.badge_outlined, size: 20),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'PM', child: Text('Product Manager (PM)')),
                        DropdownMenuItem(value: 'PO', child: Text('Product Owner (PO)')),
                        DropdownMenuItem(value: 'TPM', child: Text('Technical Program Manager (TPM)')),
                        DropdownMenuItem(value: 'PgM', child: Text('Program Manager (PgM)')),
                        DropdownMenuItem(value: 'Executive', child: Text('Executive / Stakeholder')),
                        DropdownMenuItem(value: 'Admin', child: Text('System Administrator')),
                      ],
                      onChanged: (val) {
                        if (val != null) {
                          setState(() {
                            _signupRole = val;
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 18),
                    SizedBox(
                      width: double.infinity,
                      height: 44,
                      child: FilledButton.icon(
                        icon: state.loading
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Colors.white),
                              )
                            : const Icon(Icons.arrow_forward, size: 18),
                        label: Text(state.loading ? 'Creating Account...' : 'Get Started with VeriVoice'),
                        onPressed: state.loading
                            ? null
                            : () {
                                final email = _signupEmailCtrl.text.trim();
                                if (email.isEmpty || !email.contains('@')) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Please enter a valid email address'),
                                    ),
                                  );
                                  return;
                                }
                                notifier.signUp(
                                  email: email,
                                  name: _signupNameCtrl.text.trim().isNotEmpty
                                      ? _signupNameCtrl.text.trim()
                                      : null,
                                  role: _signupRole,
                                );
                              },
                      ),
                    ),
                    const SizedBox(height: 14),
                    Center(
                      child: TextButton(
                        onPressed: () {
                          setState(() {
                            _isSignUpMode = false;
                          });
                        },
                        child: const Text('Already have a corporate login? Use SSO'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
