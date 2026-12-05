classdef TestWindowsBuildPublication < matlab.unittest.TestCase
    methods (TestClassSetup)
        function addBuildPath(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
        end
    end

    methods (Test)
        function publishesACompleteBundleForEachEdition(testCase)
            files = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            for edition = ["standard", "pro"]
                output = fullfile(files.Folder, edition);
                [staged, exe, manifest] = bundle(files.Folder, edition, "first", true);
                publish_windows_build(staged, output, exe, manifest);
                testCase.verifyFalse(isfolder(staged));
                verifyBundle(testCase, output, exe, manifest);

                [staged, exe, manifest] = bundle(files.Folder, edition, "zip", true);
                installer = fullfile(staged, 'installer');
                zip_file = [exe '_Installer.zip'];
                zip(fullfile(installer, zip_file), {[exe '_Installer.exe']}, installer);
                delete(fullfile(installer, [exe '_Installer.exe']));
                publish_windows_build(staged, output, exe, manifest);
                verifyBundle(testCase, output, exe, manifest, zip_file);
                testCase.verifyFalse(isfile(fullfile(output, 'installer', [exe '_Installer.exe'])));
                extracted = tempname(files.Folder);
                unzip(fullfile(output, 'installer', zip_file), extracted);
                testCase.verifyEqual(fileread(fullfile(extracted, [exe '_Installer.exe'])), manifest.BuildId);

                [staged, exe, manifest] = bundle(files.Folder, edition, "second", false);
                publish_windows_build(staged, output, exe, manifest);
                verifyBundle(testCase, output, exe, manifest);
                testCase.verifyFalse(isfolder(fullfile(files.Folder, "." + edition + "-previous")));
            end
        end

        function incompleteInstallerPreservesThePreviousBundle(testCase)
            files = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            for edition = ["standard", "pro"]
                output = fullfile(files.Folder, edition);
                [initial, exe, previous] = bundle(files.Folder, edition, "previous", true);
                publish_windows_build(initial, output, exe, previous);

                [failed, exe, current] = bundle(files.Folder, edition, "incomplete", true);
                delete(fullfile(failed, 'installer', [exe '_Installer.exe']));
                writeArtifact(fullfile(failed, 'installer', [exe '_Installer.zip']), "");
                writeArtifact(fullfile(failed, 'installer', 'another_Installer.zip'), "unrelated");
                testCase.verifyError(@() publish_windows_build(failed, output, exe, current), ...
                    'build_windows:incompleteOutput');
                verifyBundle(testCase, output, exe, previous);
                testCase.verifyFalse(isfile(fullfile(failed, 'edition-manifest.json')));
            end
        end

        function lockedPublicationDoesNotModifyThePreviousBundle(testCase)
            files = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            output = fullfile(files.Folder, 'standard');
            [initial, exe, previous] = bundle(files.Folder, "standard", "previous", true);
            publish_windows_build(initial, output, exe, previous);
            lock_file = java.io.RandomAccessFile(fullfile(files.Folder, '.standard-publish.lock'), 'rw');
            testCase.addTeardown(@() lock_file.close());
            channel = lock_file.getChannel();
            lock = channel.tryLock();
            testCase.assertNotEmpty(lock);

            [staged, exe, manifest] = bundle(files.Folder, "standard", "locked", false);
            testCase.verifyError(@() publish_windows_build(staged, output, exe, manifest), ...
                'build_windows:publishLock');
            verifyBundle(testCase, output, exe, previous);
        end
    end
end

function [staged, exe, manifest] = bundle(parent, edition, id, make_installer)
staged = char(tempname(parent));
exe = 'ProcessInsightTool';
is_pro = edition == "pro";
if is_pro, exe = [exe 'Pro']; end
manifest = struct('Edition', char(edition), 'BuildId', char(id), 'Installer', make_installer, ...
    'Docs', is_pro, 'Samples', {{}});
application = fullfile(staged, 'application');
writeArtifact(fullfile(application, [exe '.exe']), id);
if make_installer
    writeArtifact(fullfile(staged, 'installer', [exe '_Installer.exe']), id);
end
if is_pro
    manifest.Samples = {'sample.xlsx'};
    writeArtifact(fullfile(application, 'samples', 'sample.xlsx'), id);
    writeArtifact(fullfile(application, 'docs', 'user-guide', 'user-manual.html'), id);
end
end

function verifyBundle(testCase, output, exe, manifest, installer_file)
if nargin < 5, installer_file = [exe '_Installer.exe']; end
actual = jsondecode(fileread(fullfile(output, 'edition-manifest.json')));
testCase.verifyEqual(actual.Edition, manifest.Edition);
testCase.verifyEqual(actual.BuildId, manifest.BuildId);
testCase.verifyEqual(actual.Installer, manifest.Installer);
testCase.verifyEqual(fileread(fullfile(output, 'application', [exe '.exe'])), manifest.BuildId);
testCase.verifyEqual(isfolder(fullfile(output, 'application', 'docs')), manifest.Docs);
testCase.verifyEqual(isfolder(fullfile(output, 'application', 'samples')), manifest.Docs);
if manifest.Installer
    testCase.verifyEqual(actual.InstallerFile, installer_file);
    installer_path = fullfile(output, 'installer', installer_file);
    testCase.verifyTrue(isfile(installer_path));
    if endsWith(installer_file, '.exe')
        testCase.verifyEqual(fileread(installer_path), manifest.BuildId);
    end
else
    testCase.verifyEmpty(actual.InstallerFile);
    testCase.verifyFalse(isfolder(fullfile(output, 'installer')));
end
end

function writeArtifact(path, contents)
folder = fileparts(path);
if ~isfolder(folder), mkdir(folder); end
file = fopen(path, 'w');
close_file = onCleanup(@() fclose(file));
fprintf(file, '%s', contents);
end
