bool isWhitespace(int codeUnit) {
  switch (codeUnit) {
    case 9: // \t
    case 10: // \r
    case 13: // \n
    case 32: // space
      return true;
  }
  return false;
}

bool isStringWrapper(int codeUnit) {
  switch (codeUnit) {
    case 39: // '
    case 34: // '
    case 96: // `
      return true;
  }
  return false;
}

bool isSeparator(int codeUnit) {
  switch (codeUnit) {
    case 40: // (
    case 44: // ,
    case 35: // #
    case 41: // )
    case 59: // ;
      return true;
  }
  return false;
}

String unescapeText(String name) {
  if (name.isNotEmpty) {
    var startCodeUnit = name.codeUnitAt(0);
    if (isStringWrapper(startCodeUnit)) {
      if (name.length > 1) {
        var endCodeUnit = name.codeUnitAt(name.length - 1);
        if (endCodeUnit == startCodeUnit) {
          return name.substring(1, name.length - 1);
        } else {
          return name.substring(1);
        }
      }
    }
  }
  return name;
}

/// The length of the comment starting at [position] in [sql], 0 when none
/// starts there.
///
/// A `--` comment runs to the end of its line (newline included), a `/*`
/// comment to its `*/`; either runs to the end of [sql] when not closed, as
/// SQLite reads them.
int sqlCommentLength(String sql, int position) {
  if (position + 1 >= sql.length) {
    return 0;
  }
  var codeUnit = sql.codeUnitAt(position);
  var nextCodeUnit = sql.codeUnitAt(position + 1);
  if (codeUnit == 45 && nextCodeUnit == 45) {
    // --
    var end = sql.indexOf('\n', position + 2);
    return (end == -1 ? sql.length : end + 1) - position;
  }
  if (codeUnit == 47 && nextCodeUnit == 42) {
    // /*
    var end = sql.indexOf('*/', position + 2);
    return (end == -1 ? sql.length : end + 2) - position;
  }
  return 0;
}

class SqlParserIndex {
  int? position;

  @override
  String toString() {
    return 'pos: $position';
  }
}

class SqlParser {
  SqlParser(this.sql);

  final String? sql;
  int? position = 0;

  /// Skips the whitespaces and the comments (`--`, `/* */`, see
  /// [sqlCommentLength]) from [index] (or the parser position).
  ///
  /// [skip] moves the parser position past them too.
  void skipWhitespaces({bool? skip, SqlParserIndex? index}) {
    var position = index?.position ?? this.position;

    while (true) {
      if (atEnd(position)) {
        break;
      }
      var codeUnit = sql!.codeUnitAt(position!);
      if (isWhitespace(codeUnit)) {
        position++;
        continue;
      }
      var commentLength = sqlCommentLength(sql!, position);
      if (commentLength > 0) {
        position += commentLength;
        continue;
      }
      break;
    }
    if (skip == true) {
      this.position = position;
    }
    if (index != null) {
      index.position = position;
    }
  }

  bool atEnd([int? position]) {
    return (position ?? this.position) == sql!.length;
  }

  String? getNextToken({bool? skip, SqlParserIndex? index}) {
    index ??= SqlParserIndex();
    index.position ??= position;
    skipWhitespaces(skip: skip, index: index);
    if (!atEnd(index.position)) {
      var sb = StringBuffer();

      var codeUnit = sql!.codeUnitAt(index.position!);
      int? startCodeUnit;
      if (isStringWrapper(codeUnit)) {
        startCodeUnit = codeUnit;
      }
      sb.writeCharCode(codeUnit);
      index.position = index.position! + 1;

      // is separator ?
      var isTokenSeparator = false;
      if (startCodeUnit == null) {
        if (isSeparator(codeUnit)) {
          isTokenSeparator = true;
        }
      }

      if (!isTokenSeparator) {
        while (true) {
          if (atEnd(index.position)) {
            if (startCodeUnit != null) {
              return null;
            } else {
              break;
            }
          }
          codeUnit = sql!.codeUnitAt(index.position!);
          if (startCodeUnit != null) {
            sb.writeCharCode(codeUnit);
          } else {
            if (isWhitespace(codeUnit) ||
                isSeparator(codeUnit) ||
                sqlCommentLength(sql!, index.position!) > 0) {
              break;
            } else {
              sb.writeCharCode(codeUnit);
            }
          }
          index.position = index.position! + 1;
          if (codeUnit == startCodeUnit) {
            break;
          }
        }
      }
      if (skip == true) {
        position = index.position;
      }
      return sb.toString();
    } else {
      return null;
    }
  }

  bool parseToken(String token) {
    var index = SqlParserIndex()..position = position;
    var nextToken = getNextToken(index: index);
    if (token.toLowerCase() == nextToken?.toLowerCase()) {
      // skip it
      position = index.position;
      return true;
    }
    return false;
  }

  bool parseTokens(List<String> tokens) {
    var index = SqlParserIndex()..position = position;
    for (var token in tokens) {
      var nextToken = getNextToken(index: index);
      if (token.toLowerCase() != nextToken?.toLowerCase()) {
        return false;
      }
    }
    // skip them
    position = index.position;
    return true;
  }

  String getNextStatement({bool? skip, SqlParserIndex? index}) {
    skipWhitespaces(skip: skip, index: index);
    index ??= SqlParserIndex()..position = position;
    var startPosition = index.position!;
    bool? isTrigger;
    String? previousToken;
    String? beforePreviousToken;
    while (true) {
      var token = getNextToken(skip: skip, index: index);
      if (token == ';' || token == null) {
        // The whole text since the statement start (a trigger body included).
        var statement = sql!.substring(startPosition, index.position);
        isTrigger ??= _isCreateTrigger(statement);
        // A trigger body holds `;`, the trigger ends with `; END;`: an `END`
        // closing a `CASE` of the body follows no `;` (sqlite3_complete
        // reads it the same way).
        if (!isTrigger ||
            token == null ||
            (previousToken?.toLowerCase() == 'end' &&
                beforePreviousToken == ';')) {
          return statement;
        }
      }

      beforePreviousToken = previousToken;
      previousToken = token;
    }
  }

  /// True when [statement] starts with `CREATE [TEMP|TEMPORARY] TRIGGER`.
  static bool _isCreateTrigger(String statement) {
    var parser = SqlParser(statement);
    if (!parser.parseToken('create')) {
      return false;
    }
    if (!parser.parseToken('temp')) {
      parser.parseToken('temporary');
    }
    return parser.parseToken('trigger');
  }
}

/// Splits [sql] in statements, each one with its trailing `;` (the last one
/// may have none).
///
/// A `;` inside a string, a quoted name or a comment (`--`, `/* */`) does not
/// end a statement, nor one inside a trigger body (a trigger ends with
/// `; END;`). Comments before a statement are dropped, the ones inside are
/// kept. An empty [sql], or one holding only comments, gives no statement.
List<String> parseStatements(String? sql) {
  var allParser = SqlParser(sql);
  var index = SqlParserIndex()..position = allParser.position;
  var statements = <String>[];

  while (true) {
    var statement = allParser.getNextStatement(skip: true, index: index);
    if (statement == '') {
      break;
    }
    statements.add(statement);
  }
  return statements;
  /*
  // Parse a list of statements
  // Special handling for create trigger though...
  var lines = sql.split(';\n');
  var statements = <String>[];

  String currentTriggerStatement;
  for (var line in lines) {
    var parser = SqlParser(line);

    if (currentTriggerStatement == null) {
      if (parser.parseTokens(['create', 'trigger'])) {
        currentTriggerStatement = line;
      } else {
        statements.add(line);
      }
    } else {
      // add it
      currentTriggerStatement += ';\n$line';
      // Should terminate with END
      var trimmed = line.trim();
      if (trimmed.length >= 3 &&
          trimmed.substring(trimmed.length - 3, trimmed.length).toLowerCase() ==
              'end') {
        statements.add(currentTriggerStatement);
        currentTriggerStatement = null;
      }
    }
  }

  return statements;
  */
}
