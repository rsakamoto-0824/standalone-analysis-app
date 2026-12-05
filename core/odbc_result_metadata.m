function info = odbc_result_metadata(source)
% 取込データまたは出力表から、安全に引き継げる ODBC 取得件数・上限・打ち切りだけを返す。
info = [];
if istable(source), source = source.Properties.UserData; end
if ~isstruct(source) || ~isscalar(source) || ~isfield(source, 'Odbc'), return; end
odbc = source.Odbc;
if ~isstruct(odbc) || ~isscalar(odbc) || ~all(isfield(odbc, {'Rows', 'MaxRows', 'Truncated'})), return; end
if ~validCount(odbc.Rows) || ~validCount(odbc.MaxRows) || odbc.MaxRows < 1 || odbc.Rows > odbc.MaxRows
    return;
end
if ~islogical(odbc.Truncated) || ~isscalar(odbc.Truncated), return; end
info = struct('Rows', odbc.Rows, 'MaxRows', odbc.MaxRows, 'Truncated', odbc.Truncated);
end

function valid = validCount(value)
valid = isnumeric(value) && isreal(value) && isscalar(value) && isfinite(value) && value == fix(value) && value >= 0;
end
