function settings = app_settings(action, path, proposed)
constants = model_constants();
% FontSize は画面の文字の大きさ（ポイント）。12 が MATLAB の画面の標準。
FONT_SIZE_LIMITS = [8, 20];
defaults = struct('SaveFolder', pwd, 'Theme', 'ライト', 'FontSize', 12, ...
    'Kernel', constants.DEFAULT_KERNEL, 'SwingKernel', constants.DEFAULT_KERNEL, 'FitMethod', constants.DEFAULT_FIT_METHOD, ...
    'ShowPlots', true, 'InputCount', 4, 'Bins', 0, 'Factors', 3, 'Runs', 25, 'Seed', 42, ...
    'RBFWidth', 0, 'RBFRidge', 1e-8, ...
    'OdbcDsn', '', 'OdbcUser', '', 'OdbcConnectionString', '', 'OdbcMaxRows', 100000, 'OdbcTimeout', 60);
% ODBC の接続情報（Pro 版）。パスワードは設定ファイルに保存しない（画面で入れた値を起動中だけ使う）。
ODBC_MAX_ROWS_LIMITS = [1, 1000000]; ODBC_TIMEOUT_LIMITS = [1, 3600];
settings = defaults;
if strcmp(action, 'defaults'), return; end
if strcmp(action, 'load')
    if ~isfile(path), return; end
    proposed = jsondecode(fileread(path));
elseif ~strcmp(action, 'save')
    error('settings:action', '設定操作が不正です。');
end
if ~isstruct(proposed) || ~isscalar(proposed), error('settings:invalid', '設定は単一の構造体が必要です。'); end
if ~isfield(proposed, 'SwingKernel') && isfield(proposed, 'Kernel'), settings.SwingKernel = proposed.Kernel; end
fields = fieldnames(defaults);
for index = 1:numel(fields)
    name = fields{index};
    if isfield(proposed, name), settings.(name) = proposed.(name); end
end
if ~(ischar(settings.SaveFolder) || isscalar(string(settings.SaveFolder))) || ~isfolder(settings.SaveFolder)
    error('settings:folder', '保存先フォルダが存在しません。');
end
settings.SaveFolder = char(settings.SaveFolder);
if ~any(strcmp(settings.Theme, {'ライト', 'ダーク'})), error('settings:theme', 'テーマが不正です。'); end
if ~isnumeric(settings.FontSize) || ~isscalar(settings.FontSize) || settings.FontSize ~= round(settings.FontSize) ...
        || settings.FontSize < FONT_SIZE_LIMITS(1) || settings.FontSize > FONT_SIZE_LIMITS(2)
    error('settings:fontSize', '文字の大きさは%d〜%dの整数で指定してください。', FONT_SIZE_LIMITS(1), FONT_SIZE_LIMITS(2));
end
settings.FontSize = double(settings.FontSize);
validate_model_parameters(settings.Kernel, settings.FitMethod, 'settings');
validate_model_parameters(settings.SwingKernel, settings.FitMethod, 'settings', true);
validateattributes(settings.ShowPlots, {'logical', 'numeric'}, {'scalar', 'binary'});
settings.ShowPlots = logical(settings.ShowPlots);
validateattributes(settings.InputCount, {'numeric'}, {'scalar', 'integer', '>=', 1, '<=', 100});
validateattributes(settings.Bins, {'numeric'}, {'scalar', 'integer', '>=', 0, '<=', 1000});
if settings.Bins == 1, error('settings:bins', 'ビン数は0（自動）または2以上です。'); end
validateattributes(settings.Factors, {'numeric'}, {'scalar', 'integer', '>=', 1, '<=', 8});
validateattributes(settings.Runs, {'numeric'}, {'scalar', 'integer', '>=', 1, '<=', 300});
validateattributes(settings.Seed, {'numeric'}, {'scalar', 'integer', '>=', 0, '<=', 2^32 - 1});
limits = furnace_constants();
validateattributes(settings.RBFWidth, {'numeric'}, {'scalar', 'real', 'finite', '>=', 0});
validateattributes(settings.RBFRidge, {'numeric'}, {'scalar', 'real', 'finite', '>=', limits.MinimumRBFRidge, '<=', limits.MaximumRBFRidge});
for name = {'OdbcDsn', 'OdbcUser', 'OdbcConnectionString'}
    value = settings.(name{1});
    if ~(ischar(value) || (isstring(value) && isscalar(value))), error('settings:odbc', 'ODBC の接続情報は文字で入れてください。'); end
    settings.(name{1}) = strtrim(char(value));
end
if ~isempty(regexpi(settings.OdbcConnectionString, '(^|;)\s*(PWD|Password)\s*=', 'once'))
    error('settings:odbcPassword', '接続文字列にパスワード（PWD=・Password=）は入れないでください。設定ファイルに残るためです。パスワードの欄に入れてください（保存しません）。');
end
validateattributes(settings.OdbcMaxRows, {'numeric'}, {'scalar', 'integer', '>=', ODBC_MAX_ROWS_LIMITS(1), '<=', ODBC_MAX_ROWS_LIMITS(2)});
validateattributes(settings.OdbcTimeout, {'numeric'}, {'scalar', 'integer', '>=', ODBC_TIMEOUT_LIMITS(1), '<=', ODBC_TIMEOUT_LIMITS(2)});
settings.OdbcMaxRows = double(settings.OdbcMaxRows); settings.OdbcTimeout = double(settings.OdbcTimeout);
if strcmp(action, 'save')
    folder = fileparts(path);
    if ~isfolder(folder), mkdir(folder); end
    encoded = jsonencode(settings, 'PrettyPrint', true);
    temporary = [tempname(folder), '.json'];
    cleanup = onCleanup(@() removeTemporary(temporary));
    fid = fopen(temporary, 'w', 'n', 'UTF-8');
    if fid < 0, error('settings:write', '設定ファイルを開けません。'); end
    file_cleanup = onCleanup(@() fclose(fid));
    fprintf(fid, '%s', encoded); clear file_cleanup;
    [success, message] = movefile(temporary, path, 'f');
    if ~success, error('settings:write', '%s', message); end
end
end

function removeTemporary(path)
if isfile(path), delete(path); end
end
