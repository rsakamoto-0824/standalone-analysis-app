classdef TestInAppTables < matlab.unittest.TestCase
    % ファイルを経由しない画面間の表の受け渡しと、通常版の可視化を確認する。
    methods (TestClassSetup)
        function paths(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
            setup_paths();
        end
    end
    methods (Test)
        function reuseInputAndResultAcrossFeatures(testCase)
            [app, folder] = testCase.startApp('standard', 'off');
            trainer = app.page('generic'); receiver = app.page('predict');
            input = fullfile(folder, 'sample.csv');
            writetable(table([1; 2], [4; 5], ["A"; "B"], 'VariableNames', {'入力', '実測', 'Group'}), input);
            testCase.assertTrue(trainer.Source.open(input));
            original = trainer.Source.Data;
            entries = app.reusableTables(receiver);
            testCase.assertNumElements(entries, 1);
            testCase.verifyTrue(contains(entries.Label, '汎用回帰学習 / sample.csv（2行 × 3列）'));
            receiver.Source.reuse(entries);
            testCase.verifyEqual(receiver.Source.Data, original);
            testCase.verifyEmpty(receiver.Source.Path);
            testCase.verifyEqual(receiver.Source.Sheet.Value, '(アプリ内)');

            info = struct('Rows', 2, 'MaxRows', 2, 'Truncated', true);
            receiver.Result.setSource(struct('Odbc', info));
            result = table([6; 7], [4.2; 5.1], ["A"; "B"], ...
                'VariableNames', {'SourceRow', '予測値', 'Group'});
            receiver.Result.setTable('推定結果', result);
            entries = app.reusableTables(trainer);
            choice = entries(endsWith({entries.Name}, '/ 推定結果'));
            testCase.assertNumElements(choice, 1);
            trainer.Source.reuse(choice);
            reused = trainer.Source.Data;
            testCase.verifyEqual(reused.Headers, result.Properties.VariableNames);
            testCase.verifyEqual(reused.Cells, table2cell(result));
            testCase.verifyEqual(reused.RowNumbers, [6; 7]);
            testCase.verifyEqual(reused.Odbc, info);
            testCase.verifyEqual(receiver.Source.Data, original);
            testCase.verifyTrue(any(contains(trainer.Status.Value, '打ち切りあり')));
            testCase.verifyEqual(extract_numeric_columns(reused, {'予測値'}), [4.2; 5.1]);
            testCase.verifyTrue(trainer.Source.open(input), '取り込み後もファイルを開く操作を使える');
        end
        function parallelCoordinatesInStandardEdition(testCase)
            [app, folder] = testCase.startApp('standard', 'on');
            app.selectPage('generic');
            page = app.page('generic');
            data = table((1:4)', [8; 9; 7; 5], ["a"; "a"; "b"; "b"], 'VariableNames', {'X1', 'X2', 'Group'});
            input = fullfile(folder, 'sample.csv'); writetable(data, input);
            testCase.assertTrue(page.Source.open(input));
            explorer = page.Explorer;
            testCase.verifyEqual(explorer.Kind.ItemsData, {'trend', 'parallel', 'sets', 'sankey', 'alluvial'});
            explorer.configure(struct('Kind', 'parallel', 'Columns', {{'X1', 'X2'}}, 'Color', 'Group')); explorer.draw();
            testCase.assertEqual(explorer.chartNames(), {'Parallel Coordinates'});
            ax = explorer.Result.Charts{1};
            testCase.verifyEqual(numel(findobj(ax, 'Type', 'line')), 2, 'Groupを2色で描く');
            output = fullfile(folder, 'parallel.png');
            explorer.Result.exportFigureTo(1, output);
            testCase.verifyTrue(isfile(output));
            testCase.verifyError(@() explorer.configure(struct('Kind', 'pca')), 'DataExplorer:proOnly');
        end
        function tableReuseRejectsNonscalarColumns(testCase)
            result = table([1, 2; 3, 4], 'VariableNames', {'複数値'});
            testCase.verifyError(@() result_table_to_input(result, '集計表'), 'result_table_to_input:invalidColumn');
        end
    end
    methods (Access = private)
        function [app, folder] = startApp(testCase, edition, visible)
            testCase.assumeTrue(strcmp(version('-release'), '2025b') || strcmp(getenv('PROCESS_INSIGHT_DEV_RELEASE'), 'allow'));
            files = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            folder = files.Folder;
            window = uifigure('Visible', visible);
            testCase.addTeardown(@() delete(window));
            app = AnalysisController(window, edition, folder);
            app.AlertFcn = @(message, varargin) error('TestInAppTables:alert', '%s', message);
        end
    end
end
