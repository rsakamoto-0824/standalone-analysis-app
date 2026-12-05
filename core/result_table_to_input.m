function data = result_table_to_input(result, name)
% アプリの結果表を、ファイルを経由せず列割当の入力にする。
headers = result.Properties.VariableNames;
cells = table2cell(result);
if ~isempty(result.Properties.RowNames)
    row_header = matlab.lang.makeUniqueStrings(result.Properties.DimensionNames(1), headers);
    headers = [row_header, headers];
    cells = [result.Properties.RowNames, cells];
end
for column = 1:numel(headers)
    if ~all(cellfun(@isInputValue, cells(:, column)))
        error('result_table_to_input:invalidColumn', '列「%s」に1セルで扱えない値があるため、この表を入力として使えません。', headers{column});
    end
end
row_numbers = (1:height(result))';
if ismember('SourceRow', result.Properties.VariableNames)
    source_rows = result.SourceRow;
    if isnumeric(source_rows) && iscolumn(source_rows) && all(isfinite(source_rows) & source_rows > 0 & source_rows == fix(source_rows))
        row_numbers = source_rows;
    end
end
data = struct('FileName', name, 'Sheet', '', 'HeaderRow', 1, 'Headers', {headers}, 'Cells', {cells}, 'RowNumbers', row_numbers);
odbc = odbc_result_metadata(result);
if ~isempty(odbc), data.Odbc = odbc; end
end

function supported = isInputValue(value)
% 列割当先が扱える1行分の数値・文字・日時・空欄を、その型のまま通す。
supported = isempty(value) || (ischar(value) && isrow(value)) || ...
    (isscalar(value) && (isnumeric(value) || islogical(value) || isstring(value) || ...
    iscategorical(value) || isdatetime(value) || isduration(value) || isa(value, 'missing')));
end
