import 'package:arise/ui/form_video.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('form video search url', () {
    final u = formVideoUri('Knee Push-Up');
    expect(u.host, 'www.youtube.com');
    expect(
      u.queryParameters['search_query'],
      'Knee Push-Up proper form tutorial',
    );
  });
}
