import 'package:sqflite_exp1_support/exp1_support.dart';
import 'package:test/test.dart';

void main() {
  test('variants', () {
    expect(exp1Variant('merged').dirName, 'exp1_app');
    expect(exp1Variant('web').platforms, {'web'});
    expect(exp1Variant('web_opfs').target, 'lib/main_opfs.dart');
    expect(exp1Variant('web_opfs').oneTabAtATime, isTrue);
    expect(() => exp1Variant('unknown'), throwsArgumentError);
    expect(exp1ScenarioTool.selectVariants('all', 'web').map((v) => v.name), [
      'web',
      'web_opfs',
      'merged',
    ]);
  });

  test('scenarios', () {
    expect(exp1Scenarios.map((scenario) => scenario.name), [
      'crud',
      'hot-reload',
      'hot-restart',
      'restart',
      'two-tabs',
    ]);
    var twoTabs = exp1ScenarioTool.selectScenarios('two-tabs').single;
    expect(twoTabs.needsApp, isFalse);
    expect(twoTabs.supports('linux'), isFalse);
  });
}
