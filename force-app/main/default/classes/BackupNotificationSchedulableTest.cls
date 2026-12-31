@IsTest
private class BackupNotificationSchedulableTest {
    
    private static DeploymentRun__c createRun(ChangePlan__c plan, Date expiresOn) {
        return new DeploymentRun__c(
            ChangePlan__c = plan.Id, Status__c = 'Completed', BackupOwner__c = UserInfo.getUserId(),
            BackupCreatedAt__c = Datetime.now().addDays(-90), BackupExpirationDate__c = expiresOn, BackupItemCount__c = 2
        );
    }
    
    @IsTest
    static void notifiesOwnersOfExpiredBackupsOnce() {
        ChangePlan__c plan = new ChangePlan__c(Status__c = 'Deployed', TargetApiVersion__c = '60.0');
        insert plan;
        DeploymentRun__c expired = createRun(plan, Date.today());
        DeploymentRun__c current = createRun(plan, Date.today().addDays(30));
        insert new List<DeploymentRun__c>{ expired, current };
        
        Test.startTest();
        new BackupNotificationSchedulable().execute(null);
        Test.stopTest();
        
        Assert.isTrue([SELECT BackupNotificationSent__c FROM DeploymentRun__c WHERE Id = :expired.Id].BackupNotificationSent__c);
        Assert.isFalse([SELECT BackupNotificationSent__c FROM DeploymentRun__c WHERE Id = :current.Id].BackupNotificationSent__c);
        Assert.areEqual(1, [SELECT COUNT() FROM AuditEvent__c WHERE EventType__c = 'BackupExpirationNotificationsSent']);
    }
    
    @IsTest
    static void doesNothingWhenNoBackupHasExpired() {
        Test.startTest();
        BackupNotificationSchedulable.checkExpiringBackups();
        Test.stopTest();
        Assert.areEqual(0, [SELECT COUNT() FROM AuditEvent__c]);
    }
    
    @IsTest
    static void dailyCheckCanBeTurnedOnAndOff() {
        Test.startTest();
        ApiVersionUpdaterController.toggleBackupSchedule(true);
        // Turning it on twice must replace the job, not fail on the duplicate name.
        ApiVersionUpdaterController.toggleBackupSchedule(true);
        Map<String, Object> status = ApiVersionUpdaterController.getBackupScheduleStatus();
        Assert.areEqual(true, status.get('scheduled'));
        Assert.areEqual('0 0 8 * * ?', status.get('cronExpression'));
        
        ApiVersionUpdaterController.toggleBackupSchedule(false);
        Assert.areEqual(false, ApiVersionUpdaterController.getBackupScheduleStatus().get('scheduled'));
        Test.stopTest();
    }
}
