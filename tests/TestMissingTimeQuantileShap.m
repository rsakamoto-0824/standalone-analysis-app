classdef TestMissingTimeQuantileShap < matlab.unittest.TestCase
    % 欠損値の扱い（行の除外・補間）、時系列の交差検証、分位点の重ね描きの要約、SHAP の2次の交互作用の確認。
    methods (TestClassSetup)
        function paths(testCase)
            root=fileparts(fileparts(mfilename('fullpath')));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root)); setup_paths();
        end
    end
    methods (Test)
        function dropRowsWithMissingValues(testCase)
            data=TestMissingTimeQuantileShap.sample();
            [processed,report]=apply_missing_rules(data,struct('Name',{'C'},'Method',{'drop'}));
            testCase.verifyEqual(processed.RowNumbers',[2,3,5,6]); testCase.verifyEqual(report.Properties.UserData.DroppedRows,1);
            testCase.verifyEqual(report.("処理した数"),1);
            % 扱いを選ばなければ、そのまま。
            [same,~]=apply_missing_rules(data,[]); testCase.verifyEqual(same,data);
            % 複数の列を「行を除く」にすると、どれかが空欄の行を除く。
            both=apply_missing_rules(data,struct('Name',{'A','C'},'Method',{'drop','drop'}));
            testCase.verifyEqual(both.RowNumbers',[2,5,6]);
            testCase.verifyError(@()apply_missing_rules(data,struct('Name','A','Method','zero')),'missing:method');
        end
        function quantileBandSummary(testCase)
            actual=(1:10)'; predictions=[actual-0.5,actual+0.5]; predictions(1,:)=NaN;
            summary=quantile_band_summary(actual,predictions,[0.1;0.9],["q1";"q9"]);
            testCase.verifyEqual(summary.("実測が予測以下の割合")(1:2),[0;1]);
            testCase.verifyEqual(summary.("実測が範囲に入る割合")(3),1); testCase.verifyEqual(summary.("行数")(3),9);
            testCase.verifyTrue(contains(summary.("備考")(3),'超えた行 0'));
        end
    end
    methods (Test, TestTags = {'Pro'})
        function fillMethodsPerColumn(testCase)
            data=TestMissingTimeQuantileShap.sample();
            % A は 1, 空欄, 4, 5, 5。
            cases={'mean',(1+4+5+5)/4; 'median',4.5; 'previous',1; 'next',4; 'linear',(1+4)/2};
            for k=1:size(cases,1)
                processed=apply_missing_rules(data,struct('Name','A','Method',cases{k,1}));
                testCase.verifyEqual(processed.Cells{2,1},cases{k,2},'AbsTol',1e-12,cases{k,1});
            end
            % 先頭・末尾の空欄：直前の値は先頭なら直後、直線は最も近い値。
            data.Cells{1,1}=missing; processed=apply_missing_rules(data,struct('Name','A','Method','previous'));
            testCase.verifyEqual(processed.Cells{1,1},4);
            processed=apply_missing_rules(data,struct('Name','B','Method','mode'));
            testCase.verifyEqual(processed.Cells{4,2},'x');
            testCase.verifyError(@()apply_missing_rules(data,struct('Name','B','Method','mean')),'missing:numericOnly');
            data.Cells(:,3)={missing}; testCase.verifyError(@()apply_missing_rules(data,struct('Name','C','Method','mean')),'missing:allMissing');
        end
        function timeSeriesCrossValidationUsesOnlyEarlierRows(testCase)
            % 時系列の順に4区間（3分割）。分割 k は区間 1〜k で学習し、区間 k+1 を評価する。最初の区間は予測なし。
            order=[5;4;3;2;1;6;7;8]; testCase.verifyEqual(time_series_folds(order,3)',[2,1,1,0,0,2,3,3]);
            testCase.verifyError(@()time_series_folds((1:5)',3),'time_series_folds:tooFewRows');
            rng(3); n=40; x=(1:n)'; y=0.5*x+randn(n,1); used={};
            report=evaluate_kernel_candidates(x,y,{'a'},3,0,0,@train,@(model,inputs) predict(model,inputs),[],struct('Mode','time','Order',x));
            testCase.verifyEqual(sum(isnan(report.OOFPredictions)),10);
            testCase.verifyTrue(all(isfinite(report.Summary.RMSE)));
            % 分割1・2・3の学習の行は、それぞれ先頭10・20・30行（未来の行を使わない）。最後は全行で学習し直す。
            testCase.verifyEqual(cellfun(@(rows) find(rows,1,'last'),used),[10,20,30,40]);
            function [model,messages,details]=train(inputs,response,~,~,rows)
                used{end+1}=rows; model=ProcessRegressionModel(inputs,response,{'x'},'linear'); messages=strings(0,1); details=[];
            end
        end
        function modelingBatchAndSearchWithTimeSplit(testCase)
            rng(4); n=48; x=[(1:n)',rand(n,1)]; y=0.2*x(:,1)+x(:,2)+0.1*randn(n,1);
            search=struct('Mode','grid','Trials',2,'Folds',3,'Seed',0,'Candidates',struct('MaxDepth',[1,2]));
            [~,trace]=search_hyperparameters(x,y,{'t','v'},'xgboost',2,struct('NumRounds',20),search,[],struct('SplitOrder',x(:,1)));
            testCase.verifyEqual(height(trace),2); testCase.verifyTrue(all(isfinite(trace.CV_RMSE)));
            conditions=modeling_conditions({},{'linear'},'exact',2,100,struct(),[],[],struct('SplitOrder',x(:,1)));
            services=struct('Trainer',@(inputs,response,condition,~) train_modeling_candidate('generic',inputs,response,{'t','v'},condition,[],[]), ...
                'Predictor',@(model,inputs) predict(model,inputs),'Shap',[]);
            records=evaluate_modeling_batch(x,y,{'t','v'},{'y'},conditions,struct('Folds',3,'Seed',0,'Bins',0,'ComputeShap',false, ...
                'Split',struct('Mode','time','Order',x(:,1))),services);
            testCase.verifyEqual(sum(isnan(records{1}.Prediction)),12); testCase.verifyTrue(contains(records{1}.Scope,'時系列'));
            testCase.verifyTrue(isfinite(records{1}.Metrics.Value(2)));
        end
        function shapInteractionsMatchTheory(testCase)
            % f = x1·x2 + x3：組 (1,2) の交互作用 2Φ12 = (x1 − 平均1)(x2 − 平均2) + 背景データの x1 と x2 の共分散（標本、1/n）、
            % ほかの組は0（背景データの行をそのまま使うため、背景の中の x1・x2 の関係が共分散として残る）。
            rng(5); background=rand(60,3); query=rand(6,3); f=@(x) x(:,1).*x(:,2)+x(:,3);
            result=calc_shap_interactions(f,background,query,{'a','b','c'},struct('MaxBackground',100));
            centre=mean(background,1); covariance=mean(background(:,1).*background(:,2))-centre(1)*centre(2);
            testCase.verifyEqual(2*result.Values(:,1,2),(query(:,1)-centre(1)).*(query(:,2)-centre(2))+covariance,'AbsTol',1e-12);
            testCase.verifyEqual(result.Values(:,1,3),zeros(6,1),'AbsTol',1e-12);
            % すべての Φ の和 = 予測 − 背景データの予測の平均、行ごとの和 = SHAP 値。
            testCase.verifyEqual(squeeze(sum(sum(result.Values,2),3)),result.Prediction-result.Base,'AbsTol',1e-12);
            testCase.verifyEqual(squeeze(sum(result.Values,3)),result.Shap,'AbsTol',1e-12);
            testCase.verifyEqual(result.Pairs.("説明変数1")(1),"a"); testCase.verifyEqual(result.Pairs.("説明変数2")(1),"b");
            % 進捗の関数で途中停止できる。説明変数が多すぎる・少なすぎるときは止める。
            testCase.verifyError(@()calc_shap_interactions(f,background,query,{'a','b','c'},struct('Progress',@(~,~,~) error('AnalysisApp:cancelled','stop'))),'AnalysisApp:cancelled');
            testCase.verifyError(@()calc_shap_interactions(@(x) sum(x,2),rand(5,11),rand(1,11),"v"+(1:11)),'shap_interaction:features');
            testCase.verifyError(@()calc_shap_interactions(@(x) x,rand(5,1),rand(1,1),{'a'}),'shap_interaction:features');
        end
    end
    methods (Static)
        function data=sample()
            % A：数値（2行目が空欄）、B：文字（4行目が空欄）、C：数値（3行目が空欄）。
            data=struct('Headers',{{'A','B','C'}},'Cells',{{1,'x',10;missing,'y',20;4,'x',missing;5,missing,40;missing,'x',50}},'RowNumbers',(2:6)');
            data.Cells{5,1}=5;
        end
    end
end
