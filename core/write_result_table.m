function write_result_table(data, path, source)
% 表を CSV / Excel へ保存する。
% ODBC で取得した表は、取得時の情報を列として保存する。
% CSV は日本語の列名が Windows の Excel で文字化けしないよう、UTF-8 の先頭に BOM を付ける。
UTF8_BOM = uint8([239, 187, 191]);
[~, ~, extension] = fileparts(path);
if ~any(strcmpi(extension, {'.csv', '.xlsx'}))
    error('write_result_table:fileType', '保存形式は CSV（.csv）または Excel（.xlsx）を選んでください。');
end
if nargin < 3, source = data; end
info = odbc_result_metadata(source);
if ~isempty(info)
    rows = height(data);
    names = matlab.lang.makeUniqueStrings({'ODBC取得件数', 'ODBC行上限', 'ODBC打ち切り'}, data.Properties.VariableNames, namelengthmax);
    state = "なし";
    if info.Truncated, state = "あり"; end
    metadata = table(repmat(info.Rows, rows, 1), repmat(info.MaxRows, rows, 1), repmat(state, rows, 1), 'VariableNames', names);
    metadata.Properties.RowNames = data.Properties.RowNames;
    data = [data, metadata];
end
write_row_names = istable(data) && ~isempty(data.Properties.RowNames);
if strcmpi(extension, '.xlsx')
    % 同じファイル名で保存し直しても、以前の取得情報や余った行を残さない。
    writetable(data, path, 'WriteRowNames', write_row_names, 'WriteMode', 'overwritesheet'); return;
end
writetable(data, path, 'WriteRowNames', write_row_names, 'Encoding', 'UTF-8');
file = fopen(path, 'r'); if file < 0, error('write_result_table:open', '保存したファイルを開けません: %s', path); end
bytes = fread(file, Inf, '*uint8'); fclose(file);
if numel(bytes) >= 3 && isequal(bytes(1:3)', UTF8_BOM), return; end
file = fopen(path, 'w'); if file < 0, error('write_result_table:open', 'ファイルへ書き込めません: %s', path); end
cleanup = onCleanup(@() fclose(file));
fwrite(file, [UTF8_BOM, bytes(:)'], 'uint8');
end
