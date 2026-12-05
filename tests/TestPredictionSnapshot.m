classdef (TestTags = {'Pro'}) TestPredictionSnapshot < matlab.unittest.TestCase
    methods (TestClassSetup)
        function paths(testCase)
            root = fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
            setup_paths();
            testCase.assumeTrue(strcmp(version('-release'), '2025b') || strcmp(getenv('PROCESS_INSIGHT_DEV_RELEASE'), 'allow'));
        end
    end
    methods (Test)
        function changingOdbcInputDuringPredictionKeepsOriginalEvaluation(testCase)
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            window = uifigure();
            testCase.addTeardown(@() delete(window));
            app = AnalysisController(window, 'pro', folder);
            app.AlertFcn = @(message, ~, ~) testCase.assertFail(message);
            app.selectPage('predict');
            page = app.page('predict');

            predicted = (1:5)';
            actual = predicted + [1; -1; 0; 2; -1];
            source_after_change = query_result_to_data({'InputB', 'Actual'}, ...
                num2cell([predicted + 20, actual + 100]), 'ODBC: Mock B', 9, false);
            source_at_start = query_result_to_data({'InputA', 'Actual'}, ...
                num2cell([predicted, actual]), 'ODBC: Mock A', numel(predicted), true);
            training = (1:12)';
            model = train_generic_gpr_model(training, sin(training));
            original_id = app.Models.add(model, '模擬モデル A', 'generic');
            other_id = app.Models.add(model, '模擬モデル B', 'generic');
            page.selectModel(original_id);
            page.Source.acceptQuery(source_at_start);
            page.Mapper.select({'InputA'});
            page.Actual.Value = 'Actual';
            page.ComputeShap.Value = false;
            app.Services.Predictor = @predictAndChangeInput;
            app.Services.Shap = @(varargin) error('test:unexpectedShap', '開始後に選んだ SHAP は今回の推定では計算しません。');

            page.run();

            testCase.verifyEqual(page.Source.Data, source_after_change);
            testCase.verifyEqual(page.Mapper.selection(), {'InputB'});
            testCase.verifyEqual(page.ModelChoice.Value, other_id);
            testCase.verifyTrue(page.ComputeShap.Value);
            output = page.Result.tableData(page.TABLE_OUTPUT);
            testCase.assertEqual(output.Properties.VariableNames, ...
                {'SourceRow', 'InputA', 'Actual', 'Actual_予測値', 'Actual_残差'});
            testCase.verifyEqual(output.SourceRow, source_at_start.RowNumbers);
            testCase.verifyEqual(output.InputA, predicted);
            testCase.verifyEqual(output.Actual, actual);
            testCase.verifyEqual(output.("Actual_予測値"), predicted);
            testCase.verifyEqual(output.("Actual_残差"), actual - predicted);
            testCase.verifyEqual(odbc_result_metadata(output), source_at_start.Odbc);
            testCase.verifyTrue(contains(page.Result.Headline.Text, '模擬モデル A'));

            metrics = page.Result.tableData('評価指標');
            testCase.verifyEqual(metrics.Value(metrics.Metric == "RMSE"), sqrt(mean((actual - predicted).^2)), 'AbsTol', 1e-12);
            page.Result.showTable(page.TABLE_OUTPUT);
            path = fullfile(folder, 'prediction.csv');
            page.Result.exportTableTo(path);
            saved = readtable(path, 'VariableNamingRule', 'preserve', 'TextType', 'string');
            testCase.verifyEqual(saved.Actual, actual);
            testCase.verifyEqual(saved.("Actual_予測値"), predicted);
            testCase.verifyEqual(saved.("ODBC取得件数"), repmat(source_at_start.Odbc.Rows, numel(predicted), 1));
            testCase.verifyEqual(saved.("ODBC行上限"), repmat(source_at_start.Odbc.MaxRows, numel(predicted), 1));
            testCase.verifyEqual(saved.("ODBC打ち切り"), repmat("あり", numel(predicted), 1));

            function prediction = predictAndChangeInput(~, inputs)
                % 別ウィンドウの SQL 結果が、予測の開始後に採用される。
                page.Source.acceptQuery(source_after_change);
                page.selectModel(other_id);
                page.Mapper.select({'InputB'});
                page.ComputeShap.Value = true;
                prediction = inputs(:, 1);
            end
        end
    end
end
