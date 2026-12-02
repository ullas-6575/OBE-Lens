import 'package:flutter/material.dart';

class LogoutScope extends InheritedWidget {
  final Future<void> Function() onLogout;
  const LogoutScope({super.key, required this.onLogout, required super.child});

  @override
  bool updateShouldNotify(LogoutScope oldWidget) =>
      onLogout != oldWidget.onLogout;
}

class LogoutButton extends StatefulWidget {
  const LogoutButton({super.key});

  @override
  State<LogoutButton> createState() => _LogoutButtonState();
}

class _LogoutButtonState extends State<LogoutButton> {
  bool _busy = false;

  Future<void> _logout(Future<void> Function() onLogout) async {
    setState(() => _busy = true);
    try {
      await onLogout();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Could not log out. Please try again. $error')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final onLogout =
        context.dependOnInheritedWidgetOfExactType<LogoutScope>()?.onLogout;
    if (onLogout == null) return const SizedBox.shrink();
    final colors = Theme.of(context).colorScheme;
    return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: FilledButton.icon(
            style: FilledButton.styleFrom(
                backgroundColor: colors.error,
                foregroundColor: colors.onError,
                minimumSize: const Size(112, 48),
                textStyle: const TextStyle(fontWeight: FontWeight.bold)),
            onPressed: _busy ? null : () => _logout(onLogout),
            icon: const Icon(Icons.logout),
            label: Text(_busy ? 'Logging out…' : 'Logout')));
  }
}
