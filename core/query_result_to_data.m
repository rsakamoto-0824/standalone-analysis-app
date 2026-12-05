function data = query_result_to_data(headers, cells, source_name, max_rows, truncated)
% クエリの結果（列名と、行 × 列の値の cell）を、Excel / CSV を開いたときと同じ形のデータ（read_input_data の戻り値）にする。
% 値は数値（double）・文字（char）・空欄（missing）にそろえる。日時は「yyyy-MM-dd HH:mm:ss」の文字にする。
% 列名が空・重複しているときは止める（SELECT で別名 AS を付けてもらう）。
% ODBC から読み込むときは、実行時の行上限と打ち切りの有無を引き継ぐ。
headers = cellstr(string(headers(:)'));
if isempty(headers), error('query:columns', 'クエリの結果に列がありません。'); end
if any(cellfun(@(name) isempty(strtrim(name)), headers))
    error('query:emptyHeader', '名前のない列があります。SELECT で「AS 列名」を付けてください。');
end
if numel(unique(headers)) ~= numel(headers)
    error('query:duplicateHeaders', '同じ名前の列があります（%s）。SELECT で「AS 別の名前」を付けてください。', strjoin(duplicates(headers), ', '));
end
if size(cells, 2) ~= numel(headers), error('query:shape', 'クエリの結果の列の数が一致しません。'); end
for index = 1:numel(cells), cells{index} = normalize(cells{index}); end
data = struct('FileName', char(source_name), 'Sheet', '', 'HeaderRow', 1, 'Headers', {headers}, 'Cells', {cells}, ...
    'RowNumbers', (1:size(cells, 1))');
if nargin >= 5
    data.Odbc = struct('Rows', size(cells, 1), 'MaxRows', max_rows, 'Truncated', logical(truncated));
end
end

function value = normalize(value)
if isempty(value) || (isscalar(value) && ~iscell(value) && ismissing(value))
    value = missing;
elseif isa(value, 'datetime')
    value = char(string(value, 'yyyy-MM-dd HH:mm:ss'));
elseif isnumeric(value) || islogical(value)
    value = double(value(1));
    if isnan(value), value = missing; end
elseif isstring(value) || ischar(value)
    value = char(value);
    if isempty(value), value = missing; end
else
    value = char(string(value));
end
end

function names = duplicates(headers)
[unique_names, ~, group] = unique(headers);
names = unique_names(accumarray(group(:), 1) > 1);
end
