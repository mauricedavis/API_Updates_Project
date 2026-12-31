@IsTest
private class CodeRefactorServiceTest {
    
    /*
    The analyzer reads saved classes, so this comment gives it an example in this class:
    insert record;
    HttpResponse res = http.send(req);
    */
    private static final String WITH_CALLOUT = 'ToolingApiService';
    
    @IsTest
    static void findsRecordChangesBeforeCallouts() {
        CodeRefactorService.CodeAnalysis analysis = ApiVersionUpdaterController.analyzeClassForRefactor('CodeRefactorServiceTest');
        Assert.areEqual('insert record;', analysis.dmlStatements[0]);
        Assert.areEqual('HttpResponse res = http.send(req);', analysis.calloutStatements[0]);
        Assert.isTrue(analysis.hasDmlBeforeCallout);
    }
    
    @IsTest
    static void reportsNoProblemWithoutRecordChanges() {
        CodeRefactorService.CodeAnalysis analysis = ApiVersionUpdaterController.analyzeClassForRefactor(WITH_CALLOUT);
        Assert.isFalse(analysis.calloutLineNumbers.isEmpty());
        Assert.isFalse(analysis.hasDmlBeforeCallout);
        Assert.isTrue(ApiVersionUpdaterController.analyzeClassForRefactor('NoSuchClassExists').calloutLineNumbers.isEmpty());
    }
    
    @IsTest
    static void previewsEachFix() {
        Map<String, String> expectedCode = new Map<String, String>{
            'FUTURE_METHOD' => '@future(callout=true)',
            'QUEUEABLE' => 'System.enqueueJob(new ' + WITH_CALLOUT + 'Callout())',
            'REORDER' => 'HttpRequest'
        };
        for (String fixOption : expectedCode.keySet()) {
            CodeRefactorService.RefactorResult result = ApiVersionUpdaterController.previewRefactor(WITH_CALLOUT, fixOption);
            Assert.isTrue(result.success, String.valueOf(result.message));
            Assert.isTrue(result.refactoredCode.contains(expectedCode.get(fixOption)), fixOption);
            Assert.areNotEqual(result.originalCode, result.refactoredCode);
            Assert.isFalse(result.changes.isEmpty());
        }
    }
    
    @IsTest
    static void explainsWhyAPreviewIsNotAvailable() {
        CodeRefactorService.RefactorResult missing = ApiVersionUpdaterController.previewRefactor('NoSuchClassExists', 'REORDER');
        Assert.isFalse(missing.success);
        Assert.isTrue(missing.message.contains('Class not found'), missing.message);
        
        CodeRefactorService.RefactorResult unknown = ApiVersionUpdaterController.previewRefactor(WITH_CALLOUT, 'OTHER');
        Assert.isFalse(unknown.success);
        Assert.isTrue(unknown.message.contains('Unknown fix option'), unknown.message);
    }
    
    @IsTest
    static void cleanupDeletesOnlyContainersFromThisApp() {
        ToolingApiMock mock = new ToolingApiMock();
        Test.setMock(HttpCalloutMock.class, mock);
        Test.startTest();
        Map<String, Object> result = ApiVersionUpdaterController.cleanupOrphanedContainers();
        Test.stopTest();
        Assert.areEqual(true, result.get('success'));
        Assert.areEqual(1, result.get('containersDeleted'));
        Assert.areEqual(1, mock.count('DELETE'));
    }
}
