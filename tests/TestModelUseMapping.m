classdef TestModelUseMapping < matlab.unittest.TestCase
    methods (TestClassSetup)
        function paths(testCase)
            here = fileparts(mfilename('fullpath'));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fileparts(here)));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(here));
            setup_paths();
            testCase.assumeTrue(strcmp(version('-release'), '2025b') || strcmp(getenv('PROCESS_INSIGHT_DEV_RELEASE'), 'allow'));
        end
    end
    methods (Test)
        function modelSwitchUsesNewPredictorsAndKeepsLegacyOperations(testCase)
            fixture = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            folder = fixture.Folder;
            index = (1:32)';
            x = sin(index / 7); y = cos(index / 9); thickness = index / 4;
            response = x + 0.4 * y + sin(thickness);
            generic = train_generic_gpr_model([x, y, thickness], response);
            in_plane = train_in_plane_model([x, y], response);
            swing = train_swing_gpr_model(thickness, response, {'RESIST_TH'}, 'squaredexponential', 'exact');
            generic_path = fullfile(folder, 'generic.mat'); save_train_model(generic, generic_path);
            plane_path = fullfile(folder, 'plane.mat'); save_train_model(in_plane, plane_path);
            swing_path = fullfile(folder, 'swing.mat'); save_train_model(swing, swing_path);
            input_path = fullfile(folder, 'input.csv');
            writetable(table(x, y, x, y, thickness, thickness, ...
                'VariableNames', {'X', 'Y', 'x1', 'x2', 'x3', 'RESIST_TH'}), input_path);

            window = uifigure('Visible', 'on');
            testCase.addTeardown(@() delete(window));
            app = AnalysisController(window, 'standard', folder);
            app.AlertFcn = @(text, title, icon) testCase.verifyNotEqual(icon, 'error', [title ': ' text]);
            app.Services.Denoise = @approximate_denoise_for_check;
            app.selectPage('predict'); page = app.page('predict');

            page.openModel(generic_path);
            testCase.verifyEmpty(findobj(page.Body, 'Type', 'uilabel', 'Text', '処理の種類'));
            testCase.verifyEqual(page.Mapper.Roles, generic.PredictorNames);
            testCase.verifyFalse(logical(page.Mapper.Dropdowns{1}.Enable));
            page.Source.open(input_path, '', 1);
            testCase.verifyEqual(page.Mapper.selection(), generic.PredictorNames);
            page.Mapper.select({'X', 'Y', 'RESIST_TH'});

            page.openModel(plane_path);
            testCase.verifyEqual(page.Mapper.Roles, in_plane.PredictorNames);
            testCase.verifyTrue(logical(page.DeriveRadius.Visible));
            testCase.verifyFalse(page.DeriveRadius.Value);
            page.DeriveRadius.Value = true; page.DeriveRadius.ValueChangedFcn([], []);
            testCase.verifyEqual(page.Mapper.Roles, {'X', 'Y'});
            testCase.verifyEqual(page.Mapper.selection(), {'X', 'Y'});
            testCase.verifyTrue(contains(string(page.ModelInfo.Value{2}), '半径'));
            page.ComputeShap.Value = false; page.run();
            output = page.Result.tableData(page.TABLE_OUTPUT);
            testCase.verifyEqual(output.("予測値"), predict_in_plane(in_plane, [x, y]), 'AbsTol', 1e-10);
            testCase.verifyTrue(ismember('OutsideTrainingRange', output.Properties.VariableNames));

            page.openModel(swing_path);
            testCase.verifyEqual(page.Mapper.selection(), {'RESIST_TH'});
            testCase.verifyFalse(logical(page.DeriveRadius.Visible));
            testCase.verifyFalse(page.DeriveRadius.Value);
            testCase.verifyTrue(logical(page.DenoiseShap.Visible));
            page.DenoiseShap.Value = true; page.run();
            output = page.Result.tableData(page.TABLE_OUTPUT);
            testCase.verifyTrue(ismember('shap_resist', output.Properties.VariableNames));

            page.openModel(generic_path);
            testCase.verifyEqual(page.Mapper.selection(), generic.PredictorNames);
            testCase.verifyFalse(logical(page.DenoiseShap.Visible));
            testCase.verifyFalse(page.DenoiseShap.Value);
            record = struct('InputNames', {{'幅', '高さ', '膜厚'}});
            id = app.Models.add(generic, '学習したモデル', 'generic', record);
            page.selectModel(id);
            testCase.verifyEqual(page.Mapper.Roles, {'幅', '高さ', '膜厚'});
            testCase.verifyEqual(page.Mapper.selection(), repmat({ColumnMapper.NONE}, 1, 3));
        end

        function reloadedGenericModelKeepsThirdInput(testCase)
            fixture = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            folder = fixture.Folder;
            angle = linspace(0, 2 * pi, 32)';
            radius = linspace(1, 2, numel(angle))';
            x = radius .* cos(angle); y = radius .* sin(angle);
            model = train_generic_gpr_model([x, y, radius], radius);
            input = [x, y, radius + 0.2];
            expected = predict(model, input);
            testCase.verifyGreaterThan(max(abs(expected - predict(model, [x, y, radius]))), 1e-3);
            path = fullfile(folder, 'input.csv');
            writetable(array2table(input, 'VariableNames', model.PredictorNames), path);
            model_path = fullfile(folder, 'generic.mat');
            save_train_model(model, model_path);

            window = uifigure('Visible', 'on');
            testCase.addTeardown(@() delete(window));
            app = AnalysisController(window, 'standard', folder);
            app.AlertFcn = @(text, title, icon) testCase.verifyNotEqual(icon, 'error', [title ': ' text]);
            app.selectPage('predict'); page = app.page('predict');
            id = app.Models.add(model, '学習した汎用モデル', 'generic');
            page.selectModel(id);
            page.ComputeShap.Value = false;
            page.Source.open(path, '', 1);
            page.run();
            before = page.Result.tableData(page.TABLE_OUTPUT);

            page.openModel(model_path);
            testCase.verifyEqual(page.Mapper.selection(), model.PredictorNames);
            testCase.verifyTrue(logical(page.DeriveRadius.Visible));
            testCase.verifyFalse(page.DeriveRadius.Value);
            page.run();
            after = page.Result.tableData(page.TABLE_OUTPUT);
            testCase.verifyEqual(after.("予測値"), expected, 'AbsTol', 1e-10);
            testCase.verifyEqual(after.("予測値"), before.("予測値"), 'AbsTol', 1e-10);
        end
    end
end
