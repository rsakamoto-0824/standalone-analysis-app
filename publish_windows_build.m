function publish_windows_build(staged, output, executable, manifest)
% 検証済みの一式を同じディスク上で切り替える。切り替えに失敗したら直前の版を戻す。
staged = char(staged);
output = char(output);
application = fullfile(staged, 'application');
installer = fullfile(staged, 'installer');
if ~isfile(fullfile(application, [executable '.exe']))
    error('build_windows:incompleteOutput', '作業先に実行ファイルがありません。直前の配布物を保持します。');
end
manifest.InstallerFile = '';
if manifest.Installer
    % MATLAB Compiler は容量に応じて ZIP か exe を生成する。両方ある場合は ZIP を配布する。
    candidates = {[executable '_Installer.zip'], [executable '_Installer.exe']};
    for index = 1:numel(candidates)
        path = fullfile(installer, candidates{index});
        if ~isfile(path), continue; end
        artifact = dir(path);
        if ~isempty(artifact) && artifact.bytes > 0
            manifest.InstallerFile = artifact.name;
            break
        end
    end
    if isempty(manifest.InstallerFile)
        error('build_windows:incompleteOutput', '作業先に配布できるインストーラー（exe または ZIP）がありません。直前の配布物を保持します。');
    end
elseif isfolder(installer)
    error('build_windows:incompleteOutput', '実行ファイルのみのビルドにインストーラーのフォルダがあります。');
end
if manifest.Docs && ~isfile(fullfile(application, 'docs', 'user-guide', 'user-manual.html'))
    error('build_windows:incompleteOutput', '作業先に利用手順書がありません。直前の配布物を保持します。');
end
for index = 1:numel(manifest.Samples)
    if ~isfile(fullfile(application, 'samples', manifest.Samples{index}))
        error('build_windows:incompleteOutput', '作業先にサンプル %s がありません。直前の配布物を保持します。', ...
            manifest.Samples{index});
    end
end
writeManifest(fullfile(staged, 'edition-manifest.json'), manifest);

[parent, edition] = fileparts(output);
lock_file = java.io.RandomAccessFile(fullfile(parent, ['.' edition '-publish.lock']), 'rw');
close_lock = onCleanup(@() lock_file.close());
try
    channel = lock_file.getChannel();
    lock = channel.tryLock();
catch cause
    error('build_windows:publishLock', '配布物の更新に必要なロックを取得できませんでした（%s）。', cause.message);
end
if isempty(lock)
    error('build_windows:publishLock', '同じ版の配布物を別の処理で更新しています。少し待ってから再実行してください。');
end

backup = fullfile(parent, ['.' edition '-previous']);
if isfolder(backup)
    % 中断された更新のあと、次に実行したときに直前の一式を回復できるようにする。
    if isfolder(output)
        rmdir(backup, 's');
    else
        renameFolder(backup, output);
    end
end
if isfolder(output)
    renameFolder(output, backup);
end
try
    renameFolder(staged, output);
catch cause
    if isfolder(backup)
        try
            renameFolder(backup, output);
        catch rollback_error
            failure = MException('build_windows:publishRollback', ...
                '配布物の更新と復元に失敗しました。直前の配布物は %s にあります。', backup);
            throw(addCause(addCause(failure, cause), rollback_error));
        end
    end
    rethrow(cause);
end
if isfolder(backup)
    [removed, message] = rmdir(backup, 's');
    if ~removed
        warning('build_windows:removePrevious', '新しい配布物を配置しましたが、退避フォルダ %s を消せませんでした（%s）。', backup, message);
    end
end
end

function writeManifest(path, manifest)
file = fopen(path, 'w', 'n', 'UTF-8');
if file < 0, error('build_windows:manifest', '版の確認ファイルを保存できません。'); end
close_file = onCleanup(@() fclose(file));
fprintf(file, '%s', jsonencode(manifest, 'PrettyPrint', true));
[message, number] = ferror(file);
if number ~= 0, error('build_windows:manifest', '版の確認ファイルを保存できません（%s）。', message); end
end

function renameFolder(from, to)
% コピーに切り替えると途中のファイルが配布先に出るため、名前の変更だけを許す。
options = javaArray('java.nio.file.CopyOption', 1);
options(1) = java.nio.file.StandardCopyOption.ATOMIC_MOVE;
source = java.io.File(from);
target = java.io.File(to);
try
    java.nio.file.Files.move(source.toPath(), target.toPath(), options);
catch cause
    failure = MException('build_windows:publishMove', '配布フォルダを切り替えられませんでした（%s → %s）。', from, to);
    throw(addCause(failure, cause));
end
end
