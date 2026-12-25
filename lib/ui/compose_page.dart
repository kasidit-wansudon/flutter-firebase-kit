import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../src/explain.dart';
import '../src/picture.dart';
import '../src/posts.dart';
import '../src/providers.dart';

class ComposePage extends ConsumerStatefulWidget {
  const ComposePage({super.key});

  @override
  ConsumerState<ComposePage> createState() => _ComposePageState();
}

class _ComposePageState extends ConsumerState<ComposePage> {
  final _title = TextEditingController();
  final _content = TextEditingController();
  final _pictures = <Picture>[];
  bool _isBusy = false;
  String? _message;

  @override
  void dispose() {
    _title.dispose();
    _content.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final files = await ImagePicker().pickMultiImage(maxWidth: 1600);
    String? message;
    for (final file in files) {
      if (_pictures.length == Posts.maxPictures) {
        message = 'A post has up to ${Posts.maxPictures} pictures.';
        break;
      }
      try {
        _pictures.add(Picture(await file.readAsBytes()));
      } on PictureProblem catch (problem) {
        message = problem.message;
      }
    }
    if (mounted) setState(() => _message = message);
  }

  Future<void> _publish() async {
    final posts = ref.read(postsProvider);
    if (posts == null || _isBusy) return;
    if (_title.text.trim().isEmpty) {
      return setState(() => _message = 'A post needs a title.');
    }
    if (_title.text.length > Posts.maxTitle ||
        _content.text.length > Posts.maxContent) {
      return setState(() => _message = 'This is too long.');
    }
    setState(() {
      _isBusy = true;
      _message = null;
    });
    try {
      await posts.publish(
        title: _title.text,
        content: _content.text,
        pictures: List.of(_pictures),
      );
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _message = explain(error);
      });
    }
  }

  /// Not `maxLength`: that counts a letter with its marks as one, the rules do
  /// not, and the server would refuse what the counter allows.
  InputDecoration _limited(
    String label,
    TextEditingController controller,
    int most,
  ) {
    final length = controller.text.length;
    return InputDecoration(
      labelText: label,
      counterText: '$length/$most',
      errorText: length > most ? 'Too long' : null,
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('New post')),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            TextField(
              controller: _title,
              enabled: !_isBusy,
              onChanged: (_) => setState(() {}),
              decoration: _limited('Title', _title, Posts.maxTitle),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _content,
              minLines: 5,
              maxLines: 12,
              enabled: !_isBusy,
              onChanged: (_) => setState(() {}),
              decoration: _limited('Text', _content, Posts.maxContent),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final picture in _pictures)
                  Tooltip(
                    message: 'Tap to take it out',
                    child: InkWell(
                      onTap: _isBusy
                          ? null
                          : () => setState(() => _pictures.remove(picture)),
                      child: Image.memory(
                        picture.bytes,
                        width: 88,
                        height: 88,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                if (_pictures.length < Posts.maxPictures)
                  OutlinedButton.icon(
                    onPressed: _isBusy ? null : _pick,
                    icon: const Icon(Icons.add_photo_alternate_outlined),
                    label: const Text('Add pictures'),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            if (_message case final message?)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(message),
              ),
            FilledButton(
              onPressed: _isBusy ? null : _publish,
              child: Text(_isBusy ? 'Publishing' : 'Publish'),
            ),
          ],
        ),
      ),
    ),
  );
}
