function result = run_odbc_query(connection_string, sql, max_rows, timeout_seconds)
% ODBC で SQL を実行し、結果の列名と値を返す（Pro 版）。
%   Windows：.NET の System.Data.Odbc を使う（追加の製品なしで、Windows の ODBC ドライバー・データソースに接続できる）。
%   それ以外：Database Toolbox（database・fetch）があればそれを使う。どちらもなければ止める。
% 戻り値：Headers（列名の cell）、Cells（行 × 列の値の cell）、Truncated（max_rows で打ち切ったら true）。
% 接続文字列にはパスワードが入ることがあるため、エラーの言葉に含めない。
if nargin < 3 || isempty(max_rows), max_rows = 100000; end
if nargin < 4 || isempty(timeout_seconds), timeout_seconds = 60; end
sql = strtrim(char(string(sql)));
if isempty(sql), error('odbc:sql', 'SQL を入れてください。'); end
if ispc
    result = queryWithDotNet(connection_string, sql, max_rows, timeout_seconds);
elseif exist('database', 'file') == 2 || exist('database', 'class') == 8
    result = queryWithDatabaseToolbox(connection_string, sql, max_rows);
else
    error('odbc:unavailable', 'ODBC の接続には、Windows（.NET の ODBC）か Database Toolbox が必要です。');
end
end

function result = queryWithDotNet(connection_string, sql, max_rows, timeout_seconds)
NET.addAssembly('System.Data');
connection = System.Data.Odbc.OdbcConnection(connection_string);
cleanup = onCleanup(@() connection.Close());
try
    connection.Open();
catch err
    error('odbc:connect', 'データベースに接続できません。「設定」の DSN・ユーザー名・パスワードを確かめてください。詳細: %s', hideSecret(err.message));
end
command = connection.CreateCommand(); command.CommandText = sql; command.CommandTimeout = int32(timeout_seconds);
try
    reader = command.ExecuteReader();
catch err
    error('odbc:query', 'SQL を実行できません。詳細: %s', hideSecret(err.message));
end
reader_cleanup = onCleanup(@() reader.Close());
count = double(reader.FieldCount); headers = cell(1, count);
for column = 1:count, headers{column} = char(reader.GetName(column - 1)); end
cells = cell(0, count); truncated = false;
while reader.Read()
    if size(cells, 1) >= max_rows, truncated = true; break; end
    row = cell(1, count);
    for column = 1:count, row{column} = dotNetValue(reader.GetValue(column - 1)); end
    cells(end + 1, :) = row; %#ok<AGROW> 行の数は読み終えるまで分からない
end
result = struct('Headers', {headers}, 'Cells', {cells}, 'Truncated', truncated);
clear reader_cleanup cleanup
end

function value = dotNetValue(value)
% .NET の値を MATLAB の値にする（数値は double、文字は char、日時は文字、空欄は missing）。
if isa(value, 'System.DBNull')
    value = missing;
elseif isnumeric(value) || islogical(value)
    value = double(value);
elseif isa(value, 'System.String')
    value = char(value);
elseif isa(value, 'System.Decimal')
    value = System.Decimal.ToDouble(value);
elseif isa(value, 'System.DateTime')
    value = char(value.ToString('yyyy-MM-dd HH:mm:ss'));
else
    value = char(value.ToString());
end
end

function result = queryWithDatabaseToolbox(connection_string, sql, max_rows)
% Database Toolbox はデータソース名で接続する（接続文字列の DSN・UID・PWD を取り出す）。
parts = regexp(connection_string, '(\w+)=(\{[^}]*\}|[^;]*)', 'tokens');
fields = struct('DSN', '', 'UID', '', 'PWD', '');
for index = 1:numel(parts)
    key = upper(parts{index}{1}); value = regexprep(parts{index}{2}, '^\{(.*)\}$', '$1');
    if isfield(fields, key), fields.(key) = value; end
end
if isempty(fields.DSN), error('odbc:connection', 'Database Toolbox での接続には、データソース名（DSN）が必要です。'); end
connection = database(fields.DSN, fields.UID, fields.PWD);
cleanup = onCleanup(@() close(connection));
if ~isempty(connection.Message), error('odbc:connect', 'データベースに接続できません。詳細: %s', hideSecret(connection.Message)); end
data = fetch(connection, sql, 'MaxRows', max_rows + 1);
truncated = height(data) > max_rows; data = data(1:min(height(data), max_rows), :);
result = struct('Headers', {data.Properties.VariableNames}, 'Cells', {table2cell(data)}, 'Truncated', truncated);
clear cleanup
end

function text = hideSecret(text)
% ドライバーのエラーの言葉に接続文字列が入っていても、パスワードは見せない。
text = regexprep(char(string(text)), '(?i)(PWD|Password)\s*=\s*(\{[^}]*\}|[^;]*)', '$1=***');
end
