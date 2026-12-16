import 'dart:math';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Saves a stable device id on this phone so the feed can down-weight
/// alt accounts created on the same device.
Future<void> vEnsureDeviceId() async {
  try {
    final sb = Supabase.instance.client;
    final uid = sb.auth.currentUser?.id;
    if (uid == null) return;

    final prefs = await SharedPreferences.getInstance();
    var id = prefs.getString('v_device_id');
    if (id == null || id.isEmpty) {
      final r = Random.secure();
      id = List.generate(24, (_) => r.nextInt(16).toRadixString(16)).join();
      await prefs.setString('v_device_id', id);
    }
    await sb.from('profiles').update({'device_id': id}).eq('id', uid);
  } catch (_) {}
}

Future<bool> vIsBlocked(String otherId) async {
  final sb = Supabase.instance.client;
  final me = sb.auth.currentUser?.id;
  if (me == null || me == otherId) return false;
  try {
    final row = await sb
        .from('blocks')
        .select('blocked_id')
        .eq('blocker_id', me)
        .eq('blocked_id', otherId)
        .maybeSingle();
    return row != null;
  } catch (_) {
    return false;
  }
}

String _errText(Object e) {
  if (e is PostgrestException) {
    final code = e.code != null ? ' (${e.code})' : '';
    return '${e.message}$code';
  }
  return e.toString();
}

/// Prompts, then blocks or unblocks [otherId].
/// Returns true if the user is now blocked.
Future<bool> vToggleBlock(
  BuildContext context,
  String otherId, {
  VoidCallback? onChanged,
}) async {
  final sb = Supabase.instance.client;
  final me = sb.auth.currentUser?.id;
  if (me == null) return false;

  if (me == otherId) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(
          content: Text('You cannot block yourself.'),
          backgroundColor: Color(0xFF1A1A1A),
        ));
    }
    return false;
  }

  final blocked = await vIsBlocked(otherId);
  if (!context.mounted) return blocked;

  final wantBlock = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      backgroundColor: const Color(0xFF111111),
      title: Text(
        blocked ? 'Unblock this user?' : 'Block this user?',
        style: const TextStyle(color: Colors.white, fontSize: 18),
      ),
      content: Text(
        blocked
            ? 'They will be able to interact with you again.'
            : 'You will no longer see their posts, and they cannot message or interact with you.',
        style: const TextStyle(color: Color(0xFF8A8A8A), fontSize: 14),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(d).pop(false),
          child: const Text('Cancel', style: TextStyle(color: Colors.white)),
        ),
        TextButton(
          onPressed: () => Navigator.of(d).pop(true),
          child: Text(
            blocked ? 'Unblock' : 'Block',
            style: const TextStyle(color: Color(0xFFFF5A67)),
          ),
        ),
      ],
    ),
  );
  if (wantBlock != true) return blocked;

  try {
    if (blocked) {
      await sb
          .from('blocks')
          .delete()
          .eq('blocker_id', me)
          .eq('blocked_id', otherId);
      if (context.mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(const SnackBar(
            content: Text('User unblocked'),
            backgroundColor: Color(0xFF1A1A1A),
          ));
      }
      onChanged?.call();
      return false;
    } else {
      await sb.from('blocks').insert({
        'blocker_id': me,
        'blocked_id': otherId,
      });

      // remove connection if exists (ignore errors here)
      try {
        await sb
            .from('connections')
            .delete()
            .or('and(requester.eq.$me,addressee.eq.$otherId),and(requester.eq.$otherId,addressee.eq.$me)');
      } catch (_) {}

      if (context.mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(const SnackBar(
            content: Text('User blocked'),
            backgroundColor: Color(0xFF1A1A1A),
          ));
      }
      onChanged?.call();
      return true;
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text('Block failed: ${_errText(e)}'),
          backgroundColor: const Color(0xFF1A1A1A),
          duration: const Duration(seconds: 5),
        ));
    }
    return blocked;
  }
}