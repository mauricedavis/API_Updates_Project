@IsTest
private class AnalysisServiceTest {
    
    private static final String OLD_SOURCE =
        'public class Sample {\n' +
        '    String home = URL.getSalesforceBaseUrl().toExternalForm();\n' +
        '    List<Account> rows = [SELECT Id FROM Account WITH SECURITY_ENFORCED];\n' +
        '}';
    
    private static ArtifactSnapshot__c snapshot(Decimal apiVersion) {
        return new ArtifactSnapshot__c(ArtifactType__c = 'ApexClass', FullName__c = 'Sample', ApiVersion__c = apiVersion);
    }
    
    private static Rule__mdt containsRule(String text) {
        return new Rule__mdt(
            RuleId__c = 'TEST', Severity__c = 'High', Category__c = 'Security', AppliesToType__c = 'All',
            PatternType__c = 'Contains', Pattern__c = text, Description__c = 'A test rule'
        );
    }
    
    private static Set<String> shippedRulesFound(String source, Decimal current, Decimal target) {
        Set<String> ruleIds = new Set<String>();
        for (Finding__c finding : AnalysisService.applyRules(snapshot(current), source, AnalysisService.getActiveRules(target), target)) {
            ruleIds.add(finding.RuleId__c);
        }
        return ruleIds;
    }
    
    private static Integer countMatches(Rule__mdt rule) {
        return AnalysisService.applyRules(snapshot(50.0), OLD_SOURCE, new List<Rule__mdt>{ rule }, 60.0).size();
    }
    
    @IsTest
    static void shippedRulesReportOnlyChangesTheUpgradeCrosses() {
        Assert.areEqual(
            new Set<String>{ 'BASE_URL_59', 'SECURITY_ENFORCED_67', 'SHARING_DEFAULT_67', 'USER_MODE_DEFAULT_67' },
            shippedRulesFound(OLD_SOURCE, 50.0, 68.0)
        );
        Assert.areEqual(new Set<String>{ 'BASE_URL_59' }, shippedRulesFound(OLD_SOURCE, 50.0, 66.0));
        Assert.isTrue(shippedRulesFound(OLD_SOURCE, 60.0, 66.0).isEmpty());
        Assert.isTrue(shippedRulesFound(OLD_SOURCE, 68.0, 68.0).isEmpty());
    }
    
    @IsTest
    static void shippedRulesRecogniseTheOtherChanges() {
        Assert.areEqual(new Set<String>{ 'ABSTRACT_OVERRIDE_ACCESS_65' }, shippedRulesFound('    override void run() {}', 64.0, 65.0));
        Assert.areEqual(new Set<String>{ 'JSON_EXCEPTION_63' }, shippedRulesFound('JSON.serialize(e);', 62.0, 63.0));
        Assert.areEqual(new Set<String>{ 'STRING_FORMAT_51' }, shippedRulesFound('String.format(a, b);', 50.0, 51.0));
        Assert.areEqual(new Set<String>{ 'PAGE_CONTENT_34' }, shippedRulesFound('Blob b = page.getContentAsPDF();', 33.0, 34.0));
        Assert.areEqual(new Set<String>{ 'INSTANCEOF_NULL_32' }, shippedRulesFound('Boolean b = x instanceof Account;', 31.0, 32.0));
        Assert.areEqual(new Set<String>{ 'TEST_DATA_24' }, shippedRulesFound('@isTest private class T {}', 23.0, 24.0));
        Assert.isTrue(shippedRulesFound('@isTest(SeeAllData=true) private class T {}', 23.0, 24.0).isEmpty());
    }
    
    @IsTest
    static void codeThatIsAlreadyExplicitIsNotReported() {
        String source = 'public with sharing class Sample {\n    override public void run() {}\n    void save() {\n        insert as user row;\n    }\n}';
        Assert.isTrue(shippedRulesFound(source, 60.0, 68.0).isEmpty());
    }
    
    @IsTest
    static void rulesRespectTheirLimits() {
        Assert.areEqual(1, countMatches(containsRule('SALESFORCEBASEURL')));
        Assert.areEqual(0, countMatches(containsRule('not in the source')));
        Assert.areEqual(0, countMatches(containsRule(null)));
        
        Rule__mdt triggersOnly = containsRule('Sample');
        triggersOnly.AppliesToType__c = 'ApexTrigger';
        Assert.areEqual(0, countMatches(triggersOnly));
        
        Rule__mdt largeJumps = containsRule('Sample');
        largeJumps.VersionDeltaMin__c = 11;
        Assert.areEqual(0, countMatches(largeJumps));
        
        Rule__mdt unsupported = containsRule('Sample');
        unsupported.PatternType__c = 'XMLPath';
        Assert.areEqual(0, countMatches(unsupported));
    }
    
    @IsTest
    static void savesFindingsAndCompletesTheScan() {
        Scan__c scan = new Scan__c(Status__c = 'Running');
        insert scan;
        ArtifactSnapshot__c old = snapshot(50.0);
        old.Scan__c = scan.Id;
        old.ChangedFromBaseline__c = true;
        insert old;
        
        Rule__mdt critical = containsRule('getSalesforceBaseUrl');
        critical.Severity__c = 'Critical';
        critical.Blocking__c = true;
        critical.Description__c = 'x'.repeat(300);
        Map<Id, List<Finding__c>> ruleFindings = new Map<Id, List<Finding__c>>{
            old.Id => AnalysisService.applyRules(old, OLD_SOURCE, new List<Rule__mdt>{ critical }, 65.0)
        };
        
        AnalysisService.AnalysisResultDto result = AnalysisService.analyzeSnapshots(JSON.serialize(new Map<String, Object>{
            'scanId' => scan.Id, 'snapshotIds' => new List<String>{ old.Id }, 'targetApiVersion' => 65.0, 'sourceChecked' => true
        }), ruleFindings);
        
        // One rule match, one large version jump and one change since the baseline.
        Assert.areEqual(3, result.findingsCount);
        Assert.areEqual(1, result.criticalCount);
        Assert.areEqual(1, result.warningCount);
        Assert.areEqual(1, result.infoCount);
        Assert.areEqual(1, result.blockingCount);
        Assert.areEqual(3, ApiVersionUpdaterController.getFindingsByScan(scan.Id).size());
        Assert.areEqual(1, ApiVersionUpdaterController.getFindingsSummary(scan.Id).get('Critical'));
        
        ScanService.ScanStatusDto status = ApiVersionUpdaterController.getScanStatus(scan.Id);
        Assert.areEqual('Completed', status.status);
        Assert.areEqual(true, status.summary.get('sourceChecked'));
    }
}
