function result = build_windows(edition, make_installer, sample_folder, options)
% Windows 用の exe と、MATLAB Runtime を同梱したインストーラーを作る。
%   build_windows('standard')         通常版（配布版）：ProcessInsightTool
%   build_windows('pro')              Pro版：ProcessInsightToolPro
%   build_windows(edition, false)     exe だけを作る（インストーラーを作らない）
%   build_windows('pro', true, folder)  Pro 版に同梱するサンプルを folder から取る（既定は samples\installer\pro）
%   build_windows(edition, 'Tests', false)  テストをせずにすぐビルドする（ほかの指定と組み合わせられる。例：build_windows('pro', false, '', 'Tests', false)）
% テスト：通常版は Pro 版だけの機能のテストを除いて実行する（run_tests('standard')）。Pro 版はすべて実行する。
%   'Tests', false のときはテストを省く。ソースを変えたあとは、テストありで一度確かめてから配ること。
% 同梱するもの：
%   通常版：exe だけ。サンプル（samples\separate\standard）と手順書は別に配るため、インストーラーに入れない。
%   Pro 版：samples\installer\pro のファイルすべてと、docs\user-guide の手順書。サンプルを置き換えるときはこのフォルダの
%           ファイルを差し替える（ブックの名前とシート名の条件は check_installer_samples が確かめる）。
% 配布先のクライアント PC には MATLAB がない前提。インストーラーに MATLAB Runtime を同梱するため
% （RuntimeDelivery = "installer"）、クライアント PC はインストーラーを実行するだけで使える（ZIP は展開して実行）。
% 出力：
%   build\windows\<版>\application\   exe（Pro 版はサンプル・手順書も。Runtime を別に入れる場合の配布用）
%   build\windows\<版>\installer\     MATLAB Runtime を同梱したインストーラー（exe または ZIP）
%   build\windows\<版>\edition-manifest.json
% ビルドが成功したときだけ配布先一式を切り替える。出力引数を受け取る場合は MATLAB Compiler の結果オブジェクトを返し、
% その Files が参照する実行ファイル一式を build\windows\.compiler-results に保持する（配布用は上記）。
arguments
    edition {mustBeTextScalar} = 'standard'
    make_installer (1, 1) logical = true
    sample_folder {mustBeTextScalar} = ''
    options.Tests (1, 1) logical = true
end
edition = char(edition); sample_folder = char(sample_folder);
if ~any(strcmp(edition, {'standard', 'pro'})), error('build_windows:edition', 'standard または pro を指定してください。'); end
is_pro = strcmp(edition, 'pro');
if ~is_pro && ~isempty(sample_folder)
    error('build_windows:standardSamples', '通常版のインストーラーにはサンプルを入れません（別に配ります）。サンプルのフォルダは指定しないでください。');
end
APP_VERSION = '1.0';
project_root = setup_paths();
require_r2025b();
if ~ispc || ~strcmp(computer('arch'), 'win64')
    error('build_windows:wrongPlatform', 'Windows 64bit の MATLAB R2025b で実行してください。');
end
if ~license('test', 'Compiler') || ~license('test', 'Statistics_Toolbox')
    error('build_windows:missingToolbox', 'MATLAB Compiler と Statistics and Machine Learning Toolbox が必要です。');
end
% 入口は app/launch_analysis_app.m。App Designer の AnalysisApp.mlapp を作成済みなら、そちらを優先する。
ENTRY_MLAPP = 'AnalysisApp.mlapp'; ENTRY_FUNCTION = 'launch_analysis_app.m';
entry_name = ENTRY_FUNCTION;
if isfile(fullfile(project_root, 'app', ENTRY_MLAPP)), entry_name = ENTRY_MLAPP; end
samples = struct('Files', {{}}, 'Sheets', {{}});
if is_pro
    if isempty(sample_folder), sample_folder = fullfile(project_root, 'samples', 'installer', 'pro'); end
    % ビルド中に作業フォルダを移すため、相対パスで指定されたフォルダは今のフォルダからの絶対パスにする。
    if isempty(regexp(sample_folder, '^([A-Za-z]:|[\\/])', 'once')), sample_folder = fullfile(pwd, sample_folder); end
    % サンプルはテストより前に確かめる（置き換えたブックの名前やシートの誤りで、長いテストの後に止まらないように）。
    samples = check_installer_samples(sample_folder, edition);
end
if options.Tests
    run_tests(edition);
else
    warning('build_windows:noTests', 'テストを省いてビルドします（''Tests'', false）。');
end
windows_root = fullfile(project_root, 'build', 'windows');
if ~isfolder(windows_root), mkdir(windows_root); end
output = fullfile(windows_root, edition);
build_output = tempname(windows_root);
mkdir(build_output);
cleanup_output = onCleanup(@() removeWorkFolder(build_output));
application_output = fullfile(build_output, 'application');
installer_output = fullfile(build_output, 'installer');
staging = tempname;
old_folder = pwd; old_path = path;
cleanup = onCleanup(@() restoreBuild(old_folder, old_path, staging));
manifest = prepare_edition_build(project_root, edition, staging);
rmpath(fullfile(project_root, 'app'), fullfile(project_root, 'core'));
cd(staging); addpath(fullfile(staging, 'core'), fullfile(staging, 'app'), '-begin');
clear app_edition plot_shap_figures;
executable = 'ProcessInsightTool'; application_name = 'Process Insight Tool';
if strcmp(edition, 'pro'), executable = [executable 'Pro']; application_name = [application_name ' Pro']; end

% 利用者に渡すのは（Pro 版だけ）サンプルと手順書（HTML）。動画や開発用の文書は含めない（exe を大きくしないため）。
% 通常版のサンプルと手順書は別に配るため、何も入れない。
deliverables = {};
if is_pro
    staged_samples = fullfile(staging, 'samples'); mkdir(staged_samples);
    for index = 1:numel(samples.Files)
        copyfile(fullfile(sample_folder, samples.Files{index}), staged_samples);
    end
    docs_folder = fullfile(staging, 'docs'); guide_folder = fullfile(docs_folder, 'user-guide'); mkdir(guide_folder);
    copyfile(fullfile(project_root, 'docs', 'user-guide'), guide_folder);
    if isfolder(fullfile(guide_folder, '_src')), rmdir(fullfile(guide_folder, '_src'), 's'); end
    deliverables = {staged_samples, docs_folder};
end

additional = [{fullfile(staging, 'core'), fullfile(staging, 'app')}, deliverables, {fullfile(project_root, 'README.md')}];
brand_icon = fullfile(staging, 'app', 'assets', 'pitool-icon.png');
% 起動画像（exe を起動してから画面が出るまで・インストーラーの起動中に出る絵）は、アイコンではなく起動画面
% （app/startup_splash.html）と同じ絵にする。MATLAB Compiler が 400 × 400 px に縮めるため正方形の画像を使う。
splash_image = fullfile(staging, manifest.SplashImage);
compiler_output = application_output;
compiler_results = '';
cleanup_compiler_results = onCleanup(@discardCompilerResults);
if nargout > 0
    % compiler.build.Results.Files は読取り専用。呼び出し側が受け取る場合はコンパイル時のパスを保つ。
    compiler_results_root = fullfile(windows_root, '.compiler-results', edition);
    if ~isfolder(compiler_results_root), mkdir(compiler_results_root); end
    compiler_results = tempname(compiler_results_root);
    mkdir(compiler_results);
    compiler_output = fullfile(compiler_results, 'application');
end
result = compiler.build.standaloneWindowsApplication(fullfile(staging, 'app', entry_name), ...
    'ExecutableName', executable, 'ExecutableIcon', brand_icon, 'ExecutableSplashScreen', splash_image, ...
    'OutputDir', compiler_output, 'AdditionalFiles', additional, 'Verbose', 'on');
if nargout > 0, copyfile(compiler_output, application_output); end
% Pro 版は exe と同じフォルダにもサンプルと手順書を置く（ZIP で配る場合に、利用者がすぐ開けるように）。
if is_pro
    copyfile(staged_samples, fullfile(application_output, 'samples'));
    copyfile(docs_folder, fullfile(application_output, 'docs'));
end

if make_installer
    % MATLAB Runtime を同梱し、インストール時にインターネットへ接続しない。
    % ビルドする PC に、同じ更新版の MATLAB Runtime インストーラーが必要（compiler.runtime.download で入手）。
    try
        installer_options = {'ApplicationName', application_name, 'InstallerName', [executable '_Installer'], ...
            'RuntimeDelivery', 'installer', 'Shortcut', fullfile(compiler_output, [executable '.exe']), ...
            'InstallerIcon', brand_icon, 'InstallerSplash', splash_image, 'AddRemoveProgramsIcon', brand_icon, ...
            'Version', APP_VERSION, 'Summary', '成膜・露光プロセスのモデリング・補間・実験計画をまとめて扱う解析アプリ', ...
            'OutputDir', installer_output, 'Verbose', 'on'};
        % 通常版は同梱するファイルがない（空の AdditionalFiles は渡さない）。
        if ~isempty(deliverables), installer_options = [installer_options, {'AdditionalFiles', deliverables}]; end
        compiler.package.installer(result, installer_options{:});
    catch err
        error('build_windows:installer', ['インストーラーを作れませんでした。直前の配布物はそのままです。\n' ...
            'MATLAB Runtime のインストーラーが必要です。インターネットに接続できる場合は compiler.runtime.download を実行し、' ...
            '接続できない場合は表示された URL から入手して［設定］→［MATLAB Compiler］で場所を指定してから、build_windows をやり直してください。\n詳細: %s'], ...
            err.message);
    end
end

manifest.Version = APP_VERSION; manifest.Installer = make_installer; manifest.Tests = options.Tests;
manifest.SampleFolder = sample_folder; manifest.Samples = samples.Files; manifest.SampleSheets = samples.Sheets;
manifest.Docs = is_pro;
[~, manifest.BuildId] = fileparts(build_output);
publish_windows_build(build_output, output, executable, manifest);
compiler_results = '';

    function discardCompilerResults()
        removeWorkFolder(compiler_results);
    end
end

function restoreBuild(folder, previous_path, staging)
cd(folder); path(previous_path); clear app_edition plot_shap_figures;
removeWorkFolder(staging);
end

function removeWorkFolder(folder)
if ~isempty(folder) && isfolder(folder), rmdir(folder, 's'); end
end
