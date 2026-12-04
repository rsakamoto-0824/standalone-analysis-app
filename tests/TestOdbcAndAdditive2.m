classdef (TestTags = {'Pro'}) TestOdbcAndAdditive2 < matlab.unittest.TestCase
    % Pro 版の ODBC（接続文字列・結果の受け取り・設定）と、2次の交互作用つきの加法カーネル（additive2）の確認。
    % 実際のデータベースへの接続は、この確認では行わない（接続の代わりの関数で画面の流れを確かめる）。
    methods (TestClassSetup)
        function paths(testCase)
            root=fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root)); setup_paths();
        end
    end
    methods (Test)
        function connectionStringFromSettings(testCase)
            settings=app_settings('defaults'); settings.OdbcDsn='Fab DB'; settings.OdbcUser='reader';
            testCase.verifyEqual(odbc_connection_string(settings,''),'DSN=Fab DB;UID=reader');
            % セミコロンなどを含む値は {…} で囲む。
            testCase.verifyEqual(odbc_connection_string(settings,'p;w{d}'),'DSN=Fab DB;UID=reader;PWD={p;w{d}}}');
            settings.OdbcConnectionString='Driver={SQL Server};Server=s1;Trusted_Connection=Yes';
            testCase.verifyEqual(odbc_connection_string(settings,''),'Driver={SQL Server};Server=s1;Trusted_Connection=Yes');
            settings.OdbcConnectionString='DSN=x;PWD=example';
            testCase.verifyError(@()odbc_connection_string(settings,''),'odbc:password');
            empty=app_settings('defaults'); testCase.verifyError(@()odbc_connection_string(empty,''),'odbc:connection');
        end
        function settingsRejectPasswordInConnectionString(testCase)
            fixture=testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture); path=fullfile(fixture.Folder,'s.json');
            proposed=app_settings('defaults'); proposed.SaveFolder=fixture.Folder; proposed.OdbcConnectionString='DSN=x;PWD=secret';
            testCase.verifyError(@()app_settings('save',path,proposed),'settings:odbcPassword');
            proposed.OdbcConnectionString='DSN=x'; proposed.OdbcMaxRows=5000; saved=app_settings('save',path,proposed);
            testCase.verifyEqual(saved.OdbcMaxRows,5000); testCase.verifyFalse(contains(fileread(path),'PWD'));
            proposed.OdbcTimeout=0; testCase.verifyError(@()app_settings('save',path,proposed),'MATLAB:notGreaterEqual');
        end
        function queryResultBecomesData(testCase)
            cells={1,'A',datetime(2026,1,2,3,4,5);missing,"",NaN;int32(7),true,[]};
            data=query_result_to_data({'x','name','time'},cells,'ODBC: Fab');
            testCase.verifyEqual(data.Headers,{'x','name','time'}); testCase.verifyEqual(data.RowNumbers,(1:3)');
            testCase.verifyEqual(data.Cells{1,3},'2026-01-02 03:04:05'); testCase.verifyEqual(data.Cells{3,1},7);
            testCase.verifyTrue(ismissing(data.Cells{2,1}) && ismissing(data.Cells{2,2}) && ismissing(data.Cells{2,3}));
            testCase.verifyEqual(data.Cells{3,2},1);
            % 読み込んだデータと同じように列を取り出せる。
            testCase.verifyEqual(data_column(data,'name').Labels(1),"A");
            testCase.verifyError(@()query_result_to_data({'a','a'},{1,2},'x'),'query:duplicateHeaders');
            testCase.verifyError(@()query_result_to_data({'a',''},{1,2},'x'),'query:emptyHeader');
        end
        function queryWithoutOdbcStopsClearly(testCase)
            testCase.verifyError(@()run_odbc_query('DSN=x',''),'odbc:sql');
            testCase.verifyError(@()run_odbc_query('DSN=x','',[],0,true),'MATLAB:expectedPositive');
            if ~ispc && exist('database','file')~=2 && exist('database','class')~=8
                testCase.verifyError(@()run_odbc_query('DSN=x','SELECT 1'),'odbc:unavailable');
                testCase.verifyError(@()run_odbc_query('DSN=x','',[],5,true),'odbc:unavailable');
            end
        end
        function testConnectionUsesUnsavedSettings(testCase)
            testCase.assumeTrue(strcmp(version('-release'), '2025b') || strcmp(getenv('PROCESS_INSIGHT_DEV_RELEASE'), 'allow'));
            fixture = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            window = uifigure('Visible', 'off');
            testCase.addTeardown(@() delete(window));
            app = AnalysisController(window, 'pro', fixture.Folder);
            app.selectPage('settings');
            page = app.page('settings');
            observed_connection = '';
            observed_timeout = [];
            alert = '';
            fail = false;
            app.Services.OdbcConnect = @connect;
            app.AlertFcn = @recordAlert;

            page.Fields.OdbcDsn.Value = 'TestDB';
            page.Fields.OdbcUser.Value = 'reader';
            page.Fields.OdbcTimeout.Value = 30;
            page.setPassword('test-only-value');
            button = page.OdbcTestButton;
            button.ButtonPushedFcn(button, []);

            testCase.verifyEqual(observed_connection, 'DSN=TestDB;UID=reader;PWD=test-only-value');
            testCase.verifyEqual(observed_timeout, page.ODBC_TEST_MAX_TIMEOUT);
            testCase.verifyEqual(page.OdbcTestStatus.UserData, 'ok');
            testCase.verifyEqual(app.Settings.OdbcDsn, '');
            testCase.verifyEqual(app.OdbcPassword, '');
            testCase.verifyFalse(isfile(app.SettingsPath));

            fail = true;
            page.Fields.OdbcTimeout.Value = 4;
            page.Fields.OdbcTimeout.ValueChangedFcn(page.Fields.OdbcTimeout, []);
            testCase.verifyEmpty(page.OdbcTestStatus.Text);
            button.ButtonPushedFcn(button, []);
            testCase.verifyEqual(observed_timeout, 4);
            testCase.verifyEqual(page.OdbcTestStatus.Text, '接続できませんでした');
            testCase.verifyTrue(logical(button.Enable));
            testCase.verifyTrue(contains(alert, 'データベースに接続できません'));
            testCase.verifyFalse(contains(alert, 'test-only-value'));
            testCase.verifyFalse(any(contains(page.Status.Value, 'test-only-value')));

            standard_window = uifigure('Visible', 'off');
            testCase.addTeardown(@() delete(standard_window));
            standard = AnalysisController(standard_window, 'standard', fixture.Folder);
            testCase.verifyEmpty(standard.page('settings').OdbcTestButton);

            function connect(connection, seconds)
                observed_connection = connection;
                observed_timeout = seconds;
                if fail, error('test:driverFailure', '%s', connection); end
            end
            function recordAlert(message, ~, ~)
                alert = message;
            end
        end
        function additiveKernelWithInteraction(testCase)
            % y = x1 + x2 + 3·x1·x2：交互作用のない加法カーネルは積を表せず、2次の交互作用つき（additive2）は表せる。
            rng(8); n=90; x=rand(n,2)*2-1; y=x(:,1)+x(:,2)+3*x(:,1).*x(:,2)+0.05*randn(n,1);
            test=rand(200,2)*2-1; truth=test(:,1)+test(:,2)+3*test(:,1).*test(:,2);
            plain=ProcessRegressionModel(x,y,{'a','b'},'gpr_pro',2,[],struct('Additive',true));
            paired=ProcessRegressionModel(x,y,{'a','b'},'gpr_pro',2,[],struct('Additive',true,'Interaction',true));
            plain_error=sqrt(mean((predict(plain,test)-truth).^2)); paired_error=sqrt(mean((predict(paired,test)-truth).^2));
            testCase.verifyLessThan(paired_error,0.5*plain_error); testCase.verifyLessThan(paired_error,0.15);
            testCase.verifyEqual(paired.methodLabel(),'GPR（加法カーネル・2次の交互作用）');
            testCase.verifyTrue(paired.GPOptions.Interaction);
            testCase.verifyError(@()ProcessRegressionModel(x,y,{'a','b'},'gpr_pro',2,[],struct('Additive',false,'Interaction',true)),'regression:interaction');
            % 学習の条件の名前と、画面の学習の入口（カーネル名 additive2）。
            conditions=modeling_conditions({'additive2'},{'gpr'},'exact',2,100);
            testCase.verifyEqual(modeling_condition_label(conditions(1)),'GPR（加法カーネル・2次の交互作用）');
            model=train_modeling_candidate('generic',x,y,{'a','b'},conditions(1),[],[]);
            testCase.verifyTrue(model.GPOptions.Interaction);
            % カーネルの式：K = Σσ_i²k_i + σ_int² Σ_{i<j} k_i k_j。
            X=rand(4,3); theta=[log([0.5,0.7,0.9]),log([1,2,3]),log(0.8)]';
            K=mixed_gpr_kernel(X,X,theta,false(1,3),2); k=@(c,l) exp(-0.5*((X(:,c)-X(:,c)')/l).^2);
            expected=k(1,0.5)+4*k(2,0.7)+9*k(3,0.9)+0.64*(k(1,0.5).*k(2,0.7)+k(1,0.5).*k(3,0.9)+k(2,0.7).*k(3,0.9));
            testCase.verifyEqual(K,expected,'AbsTol',1e-12);
        end
    end
end
