import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/auth_service.dart';
import '../../services/cloud_sync.dart';
import '../../state/persistence.dart';
import '../l10n.dart';
import '../theme.dart';

Future<void> showCloudSyncSheet(
  BuildContext context,
  ProjectStore store, {
  VoidCallback? onChanged,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _CloudSheet(store: store, onChanged: onChanged),
  );
}

class _CloudSheet extends StatefulWidget {
  const _CloudSheet({required this.store, this.onChanged});

  final ProjectStore store;
  final VoidCallback? onChanged;

  @override
  State<_CloudSheet> createState() => _CloudSheetState();
}

class _CloudSheetState extends State<_CloudSheet> {
  final TextEditingController _code = TextEditingController();
  final CloudSyncService _cloud = CloudSyncService.instance;
  final AuthService _auth = AuthService.instance;
  bool _working = false;
  String? _localError;

  @override
  void initState() {
    super.initState();
    _cloud.loadPrefs();
    _auth.init().then((_) {
      if (_auth.signedIn) _cloud.refresh();
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  String _size(int bytes) =>
      bytes >= 1024 * 1024
          ? '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB'
          : '${(bytes / 1024).toStringAsFixed(0)} KB';

  String? _errorText(String? code) {
    switch (code) {
      case 'too-large':
        return tr(context, 'Project is too large (max 8 MB)');
      case 'sign-in-required':
        return tr(context, 'Sign in required');
      case 'code-not-found':
      case 'invalid-code':
      case 'corrupt':
      case 'chunks-missing':
        return tr(context, 'Code not found or expired');
      case 'failed':
        return tr(context, 'Cloud backup failed');
      default:
        return null;
    }
  }

  Future<void> _signIn() async {
    setState(() => _working = true);
    final ok = await _auth.signInWithGoogle();
    if (ok) await _cloud.refresh();
    if (mounted) {
      setState(() {
        _working = false;
        _localError = ok ? null : 'sign-in-required';
      });
    }
  }

  Future<void> _restore(String id) async {
    setState(() => _working = true);
    final newId = await _cloud.restore(widget.store, id);
    if (!mounted) return;
    setState(() => _working = false);
    if (newId != null) {
      widget.onChanged?.call();
      Navigator.pop(context);
    } else {
      setState(() => _localError = _cloud.error);
    }
  }

  Future<void> _importShare() async {
    setState(() {
      _working = true;
      _localError = null;
    });
    final newId = await _cloud.importShare(widget.store, _code.text);
    if (!mounted) return;
    setState(() => _working = false);
    if (newId != null) {
      widget.onChanged?.call();
      Navigator.pop(context);
    } else {
      setState(() => _localError = _cloud.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    return AnimatedBuilder(
      animation: Listenable.merge([_auth, _cloud]),
      builder: (context, _) {
        final signedIn = _auth.signedIn;
        final error = _localError ?? _cloud.error;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Material(
              color: t.panel,
              borderRadius: BorderRadius.circular(22),
              clipBehavior: Clip.antiAlias,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * 0.82,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 10, 8, 4),
                      child: Row(
                        children: [
                          Icon(Icons.cloud_outlined, color: t.link),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              tr(context, 'Cloud'),
                              style: Px.body(context, 18,
                                  weight: FontWeight.w700, color: t.text),
                            ),
                          ),
                          IconButton(
                            tooltip: tr(context, 'Close'),
                            icon: Icon(Icons.close, color: t.muted),
                            onPressed: () => Navigator.pop(context),
                          ),
                        ],
                      ),
                    ),
                    Flexible(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (!signedIn) ...[
                              Text(
                                tr(context,
                                    'Sign in to back up drawings and restore them on another device.'),
                                style: Px.body(context, 14, color: t.muted),
                              ),
                              const SizedBox(height: 14),
                              FilledButton.icon(
                                onPressed: _working ? null : _signIn,
                                icon: const Icon(Icons.login),
                                label: Text(tr(context, 'Sign in with Google')),
                              ),
                            ] else ...[
                              Row(
                                children: [
                                  CircleAvatar(
                                    radius: 18,
                                    backgroundColor: t.well,
                                    child: Icon(Icons.person_outline,
                                        color: t.text),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          _auth.user?.displayName ??
                                              tr(context, 'Account'),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: Px.body(context, 15,
                                              weight: FontWeight.w600,
                                              color: t.text),
                                        ),
                                        Text(
                                          _auth.user?.email ?? '',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style:
                                              Px.body(context, 12, color: t.muted),
                                        ),
                                      ],
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: _auth.signOut,
                                    child: Text(tr(context, 'Sign out')),
                                  ),
                                ],
                              ),
                              SwitchListTile(
                                contentPadding: EdgeInsets.zero,
                                title: Text(tr(context, 'Auto backup'),
                                    style: Px.body(context, 15, color: t.text)),
                                subtitle: Text(
                                  tr(context,
                                      'Back up automatically after changes'),
                                  style: Px.body(context, 12, color: t.muted),
                                ),
                                value: _cloud.autoBackup,
                                onChanged: (v) =>
                                    CloudSyncService.instance.setAutoBackup(v),
                              ),
                              Text(
                                '${tr(context, 'Used')}: ${_size(_cloud.usedBytes)} · '
                                '${tr(context, 'Free plan: 1 GB shared storage')}',
                                style: Px.body(context, 12, color: t.muted),
                              ),
                              const SizedBox(height: 10),
                              const Divider(height: 18),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      tr(context, 'Cloud backups'),
                                      style: Px.body(context, 15,
                                          weight: FontWeight.w600,
                                          color: t.text),
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: tr(context, 'Refresh'),
                                    icon: Icon(Icons.refresh, color: t.link),
                                    onPressed: _working
                                        ? null
                                        : () => _cloud.refresh(),
                                  ),
                                ],
                              ),
                              if (_cloud.cloudProjects.isEmpty)
                                Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 8),
                                  child: Text(
                                    tr(context, 'No cloud backups yet'),
                                    style:
                                        Px.body(context, 13, color: t.muted),
                                  ),
                                )
                              else
                                for (final p in _cloud.cloudProjects)
                                  ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    leading: Icon(Icons.art_track,
                                        color: t.muted),
                                    title: Text(p.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Px.body(context, 15,
                                            color: t.text)),
                                    subtitle: Text(
                                      '${_size(p.sizeBytes)} · '
                                      '${DateTime.fromMillisecondsSinceEpoch(p.updatedAt).toLocal().toString().split(' ').first}',
                                      style: Px.body(context, 12,
                                          color: t.muted),
                                    ),
                                    trailing: TextButton(
                                      onPressed: _working
                                          ? null
                                          : () => _restore(p.id),
                                      child:
                                          Text(tr(context, 'Restore')),
                                    ),
                                  ),
                              const Divider(height: 18),
                              Text(
                                tr(context, 'Share code'),
                                style: Px.body(context, 15,
                                    weight: FontWeight.w600, color: t.text),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: _code,
                                      textCapitalization:
                                          TextCapitalization.characters,
                                      maxLength: 8,
                                      decoration: InputDecoration(
                                        counterText: '',
                                        hintText: 'ABCD2345',
                                        filled: true,
                                        fillColor: t.well,
                                        border: OutlineInputBorder(
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          borderSide: BorderSide.none,
                                        ),
                                      ),
                                      inputFormatters: [
                                        FilteringTextInputFormatter.allow(
                                            RegExp('[a-zA-Z0-9]')),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  FilledButton(
                                    onPressed: _working ? null : _importShare,
                                    child: Text(tr(context, 'Import')),
                                  ),
                                ],
                              ),
                              Text(
                                tr(context,
                                    'Codes are created from a project menu and expire after 30 days.'),
                                style: Px.body(context, 12, color: t.muted),
                              ),
                            ],
                            if (error != null &&
                                _errorText(error) != null) ...[
                              const SizedBox(height: 12),
                              Text(
                                _errorText(error)!,
                                style: Px.body(context, 13, color: t.danger),
                              ),
                            ],
                            if (_working) ...[
                              const SizedBox(height: 12),
                              const LinearProgressIndicator(minHeight: 3),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
