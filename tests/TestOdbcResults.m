classdef (TestTags = {'Pro'}) TestOdbcResults < matlab.unittest.TestCase
    % 実DBの代わりに模擬の問い合わせを使い、SQL結果の採用と取得情報を確かめる。
    methods (TestClassSetup)
        function paths(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
            setup_paths();
        end
    end
    methods (Test)
        function acceptsOnlyCurrentSuccessfulQuery(testCase)
            settings = app_settings('defaults'); settings.OdbcDsn = 'Mock'; settings.OdbcMaxRows = 2;
            app = struct('Settings', settings, 'OdbcPassword', '', 'Services', struct('Query', @fakeQuery), 'AlertFcn', @recordAlert);
            accepted = []; alert = '';
            window = SqlQueryWindow(app, @accept);
            testCase.addTeardown(@() closeWindow(window));

            window.setSql('SELECT first_result');
            window.run();
            testCase.verifyTrue(logical(window.UseButton.Enable), window.Status.Text);
            testCase.verifyEqual(window.Result.Odbc, struct('Rows', 2, 'MaxRows', 2, 'Truncated', false));

            % HTML エディターから新しい SQL が届く操作を模擬する。
            window.Editor.Data = struct('Sql', 'SELECT failing_result', 'RunRequest', 0);
            window.Editor.DataChangedFcn(window.Editor, []);
            testCase.verifyFalse(logical(window.UseButton.Enable));
            testCase.verifyEmpty(window.Preview.Data);
            testCase.verifyTrue(contains(window.Status.Text, 'SQL が変更されました'));
            window.useData();
            testCase.verifyEmpty(accepted);

            window.run();
            testCase.verifyTrue(contains(alert, '模擬の失敗'));
            testCase.verifyFalse(logical(window.UseButton.Enable));
            testCase.verifyEmpty(window.Result);
            window.useData();
            testCase.verifyEmpty(accepted);

            % 実行中に変更されると、戻って来た古い結果も採用できない。
            window.setSql('SELECT change_during_run');
            window.run();
            testCase.verifyFalse(logical(window.UseButton.Enable));
            testCase.verifyEmpty(window.Result);
            testCase.verifyEqual(window.Sql, 'SELECT second_result');

            window.run();
            testCase.verifyTrue(logical(window.UseButton.Enable), window.Status.Text);
            window.useData();
            testCase.verifyEqual(accepted.Cells, {3; 4});
            testCase.verifyEqual(accepted.Odbc, struct('Rows', 2, 'MaxRows', 2, 'Truncated', true));

            function result = fakeQuery(~, sql, ~, ~)
                window.useData();
                testCase.verifyEmpty(accepted);
                switch sql
                    case 'SELECT failing_result'
                        error('test:queryFailed', '模擬の失敗');
                    case 'SELECT change_during_run'
                        window.setSql('SELECT second_result');
                end
                second = strcmp(sql, 'SELECT second_result');
                cells = {1; 2}; if second, cells = {3; 4}; end
                result = struct('Headers', {{'value'}}, 'Cells', {cells}, 'Truncated', second);
            end
            function accept(data)
                accepted = data;
            end
            function recordAlert(message, ~, ~)
                alert = message;
            end
        end
        function recordsCountsInExportsWithoutChangingFileInput(testCase)
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            source = query_result_to_data({'x'}, {1; 2; 3}, 'ODBC: Mock', 3, true);
            source.Odbc.SecretNote = 'synthetic-ignored-field';
            analysis_table = table([1; 2], 'VariableNames', {'予測'});
            analysis_table.Properties.UserData = struct('Odbc', source.Odbc);
            for extension = [".csv", ".xlsx"]
                path = fullfile(folder, "result" + extension);
                write_result_table(analysis_table, path);
                loaded = readtable(path, 'VariableNamingRule', 'preserve', 'TextType', 'string');
                testCase.verifyEqual(loaded.("ODBC取得件数"), [3; 3], '取得件数は出力の行数と区別する');
                testCase.verifyEqual(loaded.("ODBC行上限"), [3; 3]);
                testCase.verifyEqual(loaded.("ODBC打ち切り"), ["あり"; "あり"]);
                testCase.verifyNumElements(loaded.Properties.VariableNames, 4, '件数・上限・打ち切りだけを付ける');

                source.Odbc.Truncated = false;
                write_result_table(analysis_table, path, source);
                loaded = readtable(path, 'VariableNamingRule', 'preserve', 'TextType', 'string');
                testCase.verifyEqual(loaded.("ODBC打ち切り"), ["なし"; "なし"], '上限と同じ件数でも全件取得を区別する');

                write_result_table(table(10, 'VariableNames', {'予測'}), path);
                loaded = readtable(path, 'VariableNamingRule', 'preserve', 'TextType', 'string');
                testCase.verifyEqual(loaded.Properties.VariableNames, {'予測'}, 'ファイル入力の結果は取得情報を付けない');
                testCase.verifyEqual(loaded.("予測"), 10);
                source.Odbc.Truncated = true;
            end
            testCase.verifyEqual(odbc_result_summary(source), 'ODBC 取得 3 行・上限 3 行（打ち切りあり）');
        end
        function preparesAnalysisExportFromTheOriginalQuery(testCase)
            testCase.assumeTrue(strcmp(version('-release'), '2025b') || strcmp(getenv('PROCESS_INSIGHT_DEV_RELEASE'), 'allow'));
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            window = uifigure();
            testCase.addTeardown(@() delete(window));
            app = AnalysisController(window, 'pro', folder);
            app.AlertFcn = @(message, ~, ~) testCase.assertFail(message);
            app.selectPage('causal');
            page = app.page('causal');
            x = (1:20)';
            cells = num2cell([x, 0.5 * x + sin(x)]);
            source = query_result_to_data({'x', 'y'}, cells, 'ODBC: Mock', 20, true);
            page.Source.acceptQuery(source);
            testCase.verifyTrue(contains(page.Source.FileLabel.Text, '打ち切りあり'));
            page.selectColumns({'x', 'y'});
            page.run();
            page.Result.showTable(page.TABLE_EDGES);
            [output, ~] = page.Result.currentTable();
            testCase.assertGreaterThan(height(output), 0);
            testCase.verifyEqual(odbc_result_metadata(output), source.Odbc);

            input = fullfile(folder, 'new_input.csv');
            writetable(table(x, x.^2, 'VariableNames', {'x', 'y'}), input);
            testCase.assertTrue(page.Source.open(input));
            testCase.verifyFalse(contains(page.Source.FileLabel.Text, '打ち切りあり'));
            path = fullfile(folder, 'result.csv');
            page.Result.showTable(page.TABLE_EDGES);
            page.Result.exportTableTo(path);
            stored = readtable(path, 'VariableNamingRule', 'preserve', 'TextType', 'string');
            testCase.verifyEqual(stored.("ODBC取得件数")(1), 20);
            testCase.verifyEqual(stored.("ODBC行上限")(1), 20);
            testCase.verifyEqual(stored.("ODBC打ち切り")(1), "あり");
        end
    end
end

function closeWindow(window)
if isvalid(window), delete(window); end
end
