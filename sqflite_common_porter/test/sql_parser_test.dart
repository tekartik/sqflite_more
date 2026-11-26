import 'package:sqflite_common_porter/src/sql_parser.dart';
import 'package:test/test.dart';

void main() {
  group('sql_parser', () {
    test('isWhitespace', () {
      var whitespaces = '\t\n\r ';
      for (var codeUnit in whitespaces.codeUnits) {
        expect(isWhitespace(codeUnit), isTrue, reason: 'codeUnit: $codeUnit');
      }
      var noWhitespaces = 'ab10';
      for (var codeUnit in noWhitespaces.codeUnits) {
        expect(isWhitespace(codeUnit), isFalse);
      }
    });

    test('isStringWrapper', () {
      var stringWrapper = '\'"`';
      for (var codeUnit in stringWrapper.codeUnits) {
        expect(
          isStringWrapper(codeUnit),
          isTrue,
          reason: 'codeUnit: $codeUnit',
        );
      }
      var noStringWrapper = 'ab10 ';
      for (var codeUnit in noStringWrapper.codeUnits) {
        expect(isStringWrapper(codeUnit), isFalse);
      }
    });

    test('isSeparator', () {
      var separator = '(,#);';
      for (var codeUnit in separator.codeUnits) {
        expect(
          isSeparator(codeUnit),
          isTrue,
          reason: 'codeUnit: $codeUnit ${String.fromCharCode(codeUnit)}',
        );
      }
      var noSeparator = 'ab10 \'"`';
      for (var codeUnit in noSeparator.codeUnits) {
        expect(isSeparator(codeUnit), isFalse);
      }
    });

    test('unescapeText', () {
      expect(unescapeText('table'), 'table');
      expect(unescapeText('"table"'), 'table');
      expect(unescapeText('"table'), 'table');
      expect(unescapeText('"table`'), 'table`');
      expect(unescapeText('`table`'), 'table');
      expect(unescapeText('\'table\''), 'table');
    });

    test('getNextToken', () {
      var parser = SqlParser('test');
      expect(parser.getNextToken(), 'test');

      parser = SqlParser(' test');
      expect(parser.getNextToken(), 'test');

      parser = SqlParser('test 2');
      expect(parser.getNextToken(skip: true), 'test');
      expect(parser.getNextToken(skip: true), '2');
      expect(parser.atEnd(), isTrue);

      var index = SqlParserIndex();
      parser = SqlParser('test 2');
      expect(parser.getNextToken(index: index), 'test');
      expect(index.position, 4);
      expect(parser.getNextToken(index: index), '2');
      expect(index.position, 6);

      parser = SqlParser('test;');
      index = SqlParserIndex();
      expect(parser.getNextToken(index: index), 'test');
      expect(index.position, 4);
    });

    test('parseTokens', () {
      var parser = SqlParser('test');
      expect(parser.parseTokens(['TeSt']), isTrue);
      parser = SqlParser('test 2');
      expect(parser.parseTokens(['test', '2']), isTrue);
    });

    test('parseStatements1', () {
      var statements = parseStatements('SELECT;');
      expect(statements, ['SELECT;']);
    });

    test('parseStatements1nl', () {
      var statements = parseStatements('SELECT;\n');
      expect(statements, ['SELECT;']);
    });

    test('parseStatements1emptytext', () {
      var statements = parseStatements("'';\n");
      expect(statements, ["'';"]);
    });

    test('parseStatements2', () {
      var statements = parseStatements('SELECT;SELECT;');
      expect(statements, ['SELECT;', 'SELECT;']);
    });

    test('parseStatements4', () {
      var statements = parseStatements('SELECT;\nSELECT;');
      expect(statements, ['SELECT;', 'SELECT;']);
    });

    test('parseStatements6', () {
      var statements = parseStatements('SELECT;\nSELECT;\n');
      expect(statements, ['SELECT;', 'SELECT;']);
    });

    test('parseStatements5', () {
      var statements = parseStatements('SELECT;\nSELECT;\nSELECT;');
      expect(statements, ['SELECT;', 'SELECT;', 'SELECT;']);
    });

    test('parseStatements3', () {
      var sql = '''
S;
'';
''';
      var statements = parseStatements(sql);
      expect(statements, ['S;', "'';"]);
    });

    test('parseStatements trigger', () {
      var trigger =
          'CREATE TRIGGER t AFTER INSERT ON a BEGIN INSERT INTO b VALUES (1); '
          'INSERT INTO b VALUES (2); END;';
      var statements = parseStatements(
        'CREATE TABLE a (v TEXT);\n$trigger\nSELECT 1;',
      );
      expect(statements, ['CREATE TABLE a (v TEXT);', trigger, 'SELECT 1;']);
    });

    test('parseStatements trigger without end', () {
      var sql = 'CREATE TRIGGER t AFTER INSERT ON a BEGIN SELECT 1;';
      expect(parseStatements(sql), [sql]);
    });

    test('parseStatements trigger with case', () {
      var trigger =
          'CREATE TRIGGER t AFTER INSERT ON a BEGIN '
          "UPDATE a SET v = CASE WHEN NEW.v IS NULL THEN 'x' ELSE NEW.v END; "
          'INSERT INTO b VALUES (CASE NEW.v WHEN 1 THEN 2 END); END;';
      expect(parseStatements('$trigger\nSELECT 1;'), [trigger, 'SELECT 1;']);
    });

    test('parseStatements temp trigger', () {
      for (var temp in ['TEMP', 'temporary']) {
        var trigger =
            'CREATE $temp TRIGGER t AFTER INSERT ON a BEGIN SELECT 1; '
            'SELECT 2; END;';
        expect(parseStatements('$trigger SELECT 3;'), [trigger, 'SELECT 3;']);
      }
    });

    test('sqlCommentLength', () {
      expect(sqlCommentLength('a -- b\nc', 2), 5);
      expect(sqlCommentLength('a -- b', 2), 4);
      expect(sqlCommentLength('a /* b */ c', 2), 7);
      expect(sqlCommentLength('a /* b', 2), 4);
      expect(sqlCommentLength('a - b', 2), 0);
      expect(sqlCommentLength('a / b', 2), 0);
      expect(sqlCommentLength('a -', 2), 0);
    });

    test('getNextToken comments', () {
      var parser = SqlParser('-- c\n/* d */ test--e');
      expect(parser.getNextToken(skip: true), 'test');
      expect(parser.getNextToken(skip: true), isNull);
      expect(parser.atEnd(), isTrue);

      parser = SqlParser('x/* c */y');
      expect(parser.getNextToken(skip: true), 'x');
      expect(parser.getNextToken(skip: true), 'y');
    });

    test('parseStatements comments', () {
      var sql = '''
-- a comment; with a semicolon
CREATE TABLE n (id INTEGER PRIMARY KEY, t TEXT); -- after; the statement
/* a block; comment */
INSERT INTO n VALUES (1, 'a'); /* trailing; */ INSERT /* inside; */ INTO n VALUES (2, 'b');
-- last; comment''';
      expect(parseStatements(sql), [
        'CREATE TABLE n (id INTEGER PRIMARY KEY, t TEXT);',
        "INSERT INTO n VALUES (1, 'a');",
        "INSERT /* inside; */ INTO n VALUES (2, 'b');",
      ]);
    });

    test('parseStatements comment markers in strings', () {
      var sql = "INSERT INTO n VALUES ('-- a; /* b;', \"c -- d;\");SELECT 1;";
      expect(parseStatements(sql), [
        "INSERT INTO n VALUES ('-- a; /* b;', \"c -- d;\");",
        'SELECT 1;',
      ]);
    });

    test('parseStatements unclosed comment', () {
      expect(parseStatements('SELECT 1; /* not closed; SELECT 2;'), [
        'SELECT 1;',
      ]);
      expect(parseStatements('-- only a comment'), isEmpty);
      expect(parseStatements(''), isEmpty);
    });
  });
}
