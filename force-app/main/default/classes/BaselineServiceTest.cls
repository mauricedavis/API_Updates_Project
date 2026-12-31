@IsTest
private class BaselineServiceTest {
    
    private static Scan__c createScan(String baselineMode, Integer daysAgo) {
        Scan__c scan = new Scan__c(Status__c = 'Completed', BaselineMode__c = baselineMode, FinishedAt__c = Datetime.now().addDays(-daysAgo));
        insert scan;
        return scan;
    }
    
    private static BaselineService.BaselineEntryDto entry(String fullName, String hash) {
        BaselineService.BaselineEntryDto entry = new BaselineService.BaselineEntryDto();
        entry.artifactType = 'ApexClass';
        entry.fullName = fullName;
        entry.contentHash = hash;
        entry.apiVersion = 60.0;
        return entry;
    }
    
    @IsTest
    static void usesTheMostRecentBaseline() {
        BaselineService.storeBaseline(createScan('InstallTime', 5).Id, 'ApexClass', 'Sample', 'older', 58.0);
        BaselineService.storeBaseline(createScan('InstallTime', 1).Id, 'ApexClass', 'Sample', 'newer', 60.0);
        
        Assert.areEqual('newer', BaselineService.getBaselineHash('Sample', 'ApexClass', 'InstallTime'));
        Assert.isNull(BaselineService.getBaselineHash('Sample', 'ApexTrigger', 'InstallTime'));
        Assert.isNull(BaselineService.getBaselineHash('Sample', 'ApexClass', 'GoldenBaseline'));
        Assert.areEqual(2, BaselineService.getBaselineCount('InstallTime'));
    }
    
    @IsTest
    static void storingTwiceUpdatesTheSameEntry() {
        Scan__c scan = createScan('InstallTime', 1);
        BaselineService.storeBaseline(scan.Id, 'ApexClass', 'Sample', 'first', 58.0);
        BaselineService.storeBaseline(scan.Id, 'ApexClass', 'Sample', 'second', 60.0);
        ArtifactSnapshot__c saved = [SELECT ContentHash__c, ApiVersion__c FROM ArtifactSnapshot__c WHERE Scan__c = :scan.Id];
        Assert.areEqual('second', saved.ContentHash__c);
        Assert.areEqual(60.0, saved.ApiVersion__c);
    }
    
    @IsTest
    static void flagsOnlyComponentsThatChanged() {
        BaselineService.storeBaselineBatch(createScan('InstallTime', 5).Id, new List<BaselineService.BaselineEntryDto>{
            entry('Changed', 'old'), entry('Same', 'same')
        });
        Scan__c current = createScan('LastScan', 0);
        BaselineService.storeBaselineBatch(current.Id, new List<BaselineService.BaselineEntryDto>{
            entry('Changed', 'new'), entry('Same', 'same'), entry('BrandNew', 'any')
        });
        
        Map<String, Boolean> drift = BaselineService.checkDrift(current.Id, 'InstallTime');
        Assert.areEqual(new Map<String, Boolean>{ 'Changed' => true, 'Same' => false, 'BrandNew' => false }, drift);
        
        BaselineService.updateDriftFlags(current.Id, drift);
        ArtifactSnapshot__c flagged = [SELECT FullName__c FROM ArtifactSnapshot__c WHERE Scan__c = :current.Id AND ChangedFromBaseline__c = true];
        Assert.areEqual('Changed', flagged.FullName__c);
    }
    
    @IsTest
    static void creatingABaselineScanIsAudited() {
        Scan__c scan = BaselineService.createBaselineScan('LastScan');
        Assert.areEqual('LastScan', [SELECT BaselineMode__c FROM Scan__c WHERE Id = :scan.Id].BaselineMode__c);
        Assert.areEqual(1, [SELECT COUNT() FROM AuditEvent__c WHERE EventType__c = 'ScanStarted']);
    }
}
