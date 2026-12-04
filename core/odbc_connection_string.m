function text = odbc_connection_string(settings, password)
% ODBC の接続文字列を作る（Pro 版）。settings は app_settings の OdbcDsn・OdbcUser・OdbcConnectionString。
% 接続文字列（OdbcConnectionString）を入れたときはそれを使い、なければ DSN・ユーザー名から作る。
% パスワードは設定ファイルに保存しないため、画面で入れた値（password）をここで足す。接続文字列は記録やメッセージに出さない。
if nargin < 2, password = ''; end
custom = strtrim(char(string(settings.OdbcConnectionString)));
if ~isempty(custom)
    if ~isempty(regexpi(custom, '(^|;)\s*(PWD|Password)\s*=', 'once'))
        error('odbc:password', '接続文字列のパスワード（PWD=・Password=）は、パスワード欄に入れてください。');
    end
    text = custom;
else
    dsn = strtrim(char(string(settings.OdbcDsn)));
    if isempty(dsn), error('odbc:connection', '「設定」で ODBC のデータソース名（DSN）か接続文字列を入れてください。'); end
    text = ['DSN=' quoteValue(dsn)];
    user = strtrim(char(string(settings.OdbcUser)));
    if ~isempty(user), text = [text ';UID=' quoteValue(user)]; end
end
password = char(string(password));
if ~isempty(password), text = [text ';PWD=' quoteValue(password)]; end
end

function value = quoteValue(value)
% セミコロン・波かっこを含む値は {…} で囲む（ODBC の接続文字列の決まり）。
if any(ismember(value, ';{}=')), value = ['{' strrep(value, '}', '}}') '}']; end
end
