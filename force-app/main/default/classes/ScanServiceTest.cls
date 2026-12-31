@IsTest
private class ScanServiceTest {
    
    private static String runScan(Map<String, Object> request) {
        Test.startTest();
        String scanId = ApiVersionUpdaterController.startScan(JSON.serialize(request));
        Test.stopTest();
        return scanId;
    }
    
    @IsTest
    static void readsSourceWhenAsked() {
        ApexClass cls = [SELECT Body, ApiVersion FROM ApexClass WHERE Name = 'AccessService' AND NamespacePrefix = null];
        String scanId = runScan(new Map<String, Object>{
            'types' => new List<String>{ 'ApexClass' }, 'namespacePolicy' => 'CustomOnly', 'includeContent' => true,
            'minApiVersion' => cls.ApiVersion, 'maxApiVersion' => cls.ApiVersion,
            'targetApiVersion' => String.valueOf(cls.ApiVersion + 3)
        });
        
        ScanService.ScanStatusDto status = ApiVersionUpdaterController.getScanStatus(scanId);
        Assert.areEqual('Completed', status.status);
        // Orgs with over 500 classes at this version skip the source check and say so.
        Boolean sourceChecked = (Boolean) status.summary.get('sourceChecked');
        Assert.areEqual(status.totalArtifacts <= 500, sourceChecked);
        ArtifactSnapshot__c saved = [SELECT ContentHash__c FROM ArtifactSnapshot__c WHERE Scan__c = :scanId AND FullName__c = 'AccessService'];
        Assert.areEqual(sourceChecked ? ContentService.computeHash(cls.Body) : null, saved.ContentHash__c);
    }
    
    @IsTest
    static void saysWhenSourceWasNotRead() {
        String scanId = runScan(new Map<String, Object>{ 'types' => new List<String>{ 'ApexTrigger' }, 'targetApiVersion' => '60.0' });
        Assert.areEqual(false, ApiVersionUpdaterController.getScanStatus(scanId).summary.get('sourceChecked'));
    }
    
    @IsTest
    static void recordsWhyAScanFailed() {
        String scanId = runScan(new Map<String, Object>{ 'types' => new List<String>(), 'targetApiVersion' => 'latest' });
        ScanService.ScanStatusDto status = ApiVersionUpdaterController.getScanStatus(scanId);
        Assert.areEqual('Failed', status.status);
        Assert.isNotNull(status.summary.get('error'));
    }
    
    @IsTest
    static void aRunningScanMustBeCancelledBeforeItIsDeleted() {
        Scan__c scan = new Scan__c(Status__c = 'Running', StartedAt__c = Datetime.now());
        insert scan;
        try {
            ApiVersionUpdaterController.deleteScan(scan.Id);
            Assert.fail('Expected an exception');
        } catch (AuraHandledException e) {
            Assert.isTrue(e.getMessage().contains('Cancel it first'), e.getMessage());
        }
        
        ApiVersionUpdaterController.cancelScan(scan.Id);
        Assert.areEqual('Cancelled', ApiVersionUpdaterController.getScanStatus(scan.Id).status);
        ApiVersionUpdaterController.deleteScan(scan.Id);
        Assert.isNull(ApiVersionUpdaterController.getScanStatus(scan.Id));
    }
    
    @IsTest
    static void deletingAScanDeletesEverythingItCreated() {
        Scan__c scan = new Scan__c(Status__c = 'Completed', StartedAt__c = Datetime.now());
        insert scan;
        ArtifactSnapshot__c snapshot = new ArtifactSnapshot__c(Scan__c = scan.Id, ArtifactType__c = 'ApexClass', FullName__c = 'Sample');
        insert snapshot;
        insert new Finding__c(ArtifactSnapshot__c = snapshot.Id, Severity__c = 'Info', Category__c = 'Drift', Summary__c = 'Changed');
        ChangePlan__c plan = new ChangePlan__c(Status__c = 'Draft', CreatedFromScan__c = scan.Id);
        insert plan;
        insert new ChangeItem__c(ChangePlan__c = plan.Id, ArtifactType__c = 'ApexClass', FullName__c = 'Sample');
        DeploymentRun__c run = new DeploymentRun__c(ChangePlan__c = plan.Id, Status__c = 'Completed');
        insert run;
        insert new BackupItem__c(DeploymentRun__c = run.Id, ArtifactType__c = 'ApexClass', FullName__c = 'Sample');
        
        ScanService.ScanStatusDto listed = ApiVersionUpdaterController.getRecentScans(10, 0L)[0];
        Assert.areEqual(1, listed.findingsCount);
        Assert.areEqual(1, listed.alertsCount);
        
        ApiVersionUpdaterController.deleteScan(scan.Id);
        
        Assert.areEqual(0, [SELECT COUNT() FROM Scan__c]);
        Assert.areEqual(0, [SELECT COUNT() FROM Finding__c]);
        Assert.areEqual(0, [SELECT COUNT() FROM ChangePlan__c]);
        Assert.areEqual(0, [SELECT COUNT() FROM BackupItem__c]);
    }
    
    @IsTest
    static void missingScansAreHandled() {
        Assert.isNull(ApiVersionUpdaterController.getScanStatus(null));
        try {
            ApiVersionUpdaterController.deleteScan(null);
            Assert.fail('Expected an exception');
        } catch (AuraHandledException e) {
            Assert.isTrue(e.getMessage().contains('required'), e.getMessage());
        }
    }
}
