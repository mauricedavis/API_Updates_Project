@IsTest
private class SessionServiceTest {
    
    private static Scan__c createScan(String status) {
        Scan__c scan = new Scan__c(Status__c = status, StartedAt__c = Datetime.now(), TargetApiVersion__c = '60.0');
        insert scan;
        return scan;
    }
    
    private static ChangePlan__c createPlan(Scan__c scan) {
        ChangePlan__c plan = new ChangePlan__c(Status__c = 'Draft', CreatedFromScan__c = scan.Id, TargetApiVersion__c = '60.0');
        insert plan;
        insert new ChangeItem__c(ChangePlan__c = plan.Id, ArtifactType__c = 'ApexClass', FullName__c = 'Sample');
        return plan;
    }
    
    @IsTest
    static void followsTheAdministratorThroughEachStep() {
        Assert.areEqual(0, ApiVersionUpdaterController.getCurrentSession().workflowStep);
        
        Assert.areEqual(1, ApiVersionUpdaterController.updateSessionScan(createScan('Running').Id).workflowStep);
        
        Scan__c scan = createScan('Completed');
        Assert.areEqual(2, ApiVersionUpdaterController.updateSessionScan(scan.Id).workflowStep);
        
        ChangePlan__c plan = createPlan(scan);
        SessionService.SessionDto session = ApiVersionUpdaterController.updateSessionPlan(plan.Id);
        Assert.areEqual(3, session.workflowStep);
        Assert.areEqual(1, session.currentChangePlanItemCount);
        Assert.isNotNull(session.currentChangePlanSourceScanName);
        
        DeploymentRun__c run = new DeploymentRun__c(ChangePlan__c = plan.Id, Status__c = 'Running');
        insert run;
        Assert.areEqual(4, ApiVersionUpdaterController.updateSessionDeploymentRun(run.Id).workflowStep);
        
        run.Status__c = 'Completed';
        run.ResultsJson__c = '{"successCount":3,"failCount":1,"totalProcessed":4}';
        update run;
        session = ApiVersionUpdaterController.viewSessionPlan(plan.Id);
        Assert.areEqual(5, session.workflowStep);
        Assert.areEqual('Completed', session.workflowStepLabel);
        Assert.areEqual(3, session.currentDeploymentSuccessCount);
        Assert.areEqual(1, session.currentDeploymentFailCount);
        Assert.areEqual(4, session.currentDeploymentTotalProcessed);
    }
    
    @IsTest
    static void aNewScanClearsTheOldPlan() {
        Scan__c scan = createScan('Completed');
        ApiVersionUpdaterController.updateSessionPlan(createPlan(scan).Id);
        Assert.isNull(ApiVersionUpdaterController.updateSessionScan(scan.Id).currentChangePlanId);
    }
    
    @IsTest
    static void clearingStartsOver() {
        ApiVersionUpdaterController.updateSessionScan(createScan('Completed').Id);
        ApiVersionUpdaterController.clearSession();
        Assert.areEqual(0, [SELECT COUNT() FROM UserSession__c WHERE User__c = :UserInfo.getUserId()]);
        Assert.areEqual(0, ApiVersionUpdaterController.getCurrentSession().workflowStep);
    }
    
    @IsTest
    static void unreadableResultsDoNotBreakTheSession() {
        ChangePlan__c plan = createPlan(createScan('Completed'));
        DeploymentRun__c run = new DeploymentRun__c(ChangePlan__c = plan.Id, Status__c = 'Failed', ResultsJson__c = 'not json');
        insert run;
        SessionService.SessionDto session = ApiVersionUpdaterController.updateSessionDeploymentRun(run.Id);
        Assert.areEqual(run.Id, session.currentDeploymentRunId);
        Assert.isNull(session.currentDeploymentSuccessCount);
        Assert.isTrue(ApiVersionUpdaterController.getDeploymentRunDetails(run.Id).containsKey('resultsParseError'));
    }
    
    @IsTest
    static void showsDeploymentErrors() {
        ChangePlan__c plan = createPlan(createScan('Completed'));
        DeploymentRun__c run = new DeploymentRun__c(
            ChangePlan__c = plan.Id, Status__c = 'Failed', ResultsJson__c = '{"error":"Something broke","stackTrace":"line 1"}'
        );
        insert run;
        Assert.areEqual('Something broke', ApiVersionUpdaterController.getDeploymentRunDetails(run.Id).get('errorMessage'));
        Assert.areEqual('Something broke', ApiVersionUpdaterController.getDeploymentErrorsForPlan(plan.Id).get('runError'));
        Assert.isNull(ApiVersionUpdaterController.getDeploymentRunDetails(null));
    }
    
    @IsTest
    static void listsPastScansAndPlans() {
        Scan__c scan = createScan('Completed');
        scan.Name__c = 'Quarterly check';
        update scan;
        ChangePlan__c plan = createPlan(scan);
        
        List<SessionService.ScanSummaryDto> scans = ApiVersionUpdaterController.getScanHistory();
        Assert.areEqual(1, scans.size());
        Assert.isTrue(scans[0].displayName.startsWith('Quarterly check ('), scans[0].displayName);
        
        List<SessionService.PlanSummaryDto> plans = ApiVersionUpdaterController.getPlanHistory();
        Assert.areEqual(plan.Id, plans[0].id);
        Assert.areEqual(scan.Id, plans[0].scanId);
        Assert.areEqual(1, plans[0].itemCount);
    }
}
