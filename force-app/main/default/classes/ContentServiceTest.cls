@IsTest
private class ContentServiceTest {
    
    @IsTest
    static void readsTheSourceOfAClass() {
        ApexClass cls = [SELECT Id, Body FROM ApexClass WHERE Name = 'AccessService' AND NamespacePrefix = null];
        ContentService.ContentDto content = ApiVersionUpdaterController.fetchContent(cls.Id, 'ApexClass');
        Assert.areEqual('AccessService', content.fullName);
        Assert.areEqual(cls.Body, content.content);
        Assert.areEqual(ContentService.computeHash(cls.Body), content.contentHash);
    }
    
    @IsTest
    static void rejectsUnknownComponentTypes() {
        try {
            ApiVersionUpdaterController.fetchContent(null, 'Flow');
            Assert.fail('Expected an exception');
        } catch (AuraHandledException e) {
            Assert.isTrue(e.getMessage().contains('Unsupported artifact type'), e.getMessage());
        }
        try {
            ContentService.sourceField('User');
            Assert.fail('Expected an exception');
        } catch (AuraHandledException e) {
            Assert.isTrue(e.getMessage().contains('Unsupported artifact type'), e.getMessage());
        }
        Assert.areEqual('Body', ContentService.sourceField('ApexTrigger'));
        Assert.areEqual('Markup', ContentService.sourceField('ApexPage'));
    }
    
    @IsTest
    static void hashesWithSha256() {
        Assert.areEqual('ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad', ContentService.computeHash('abc'));
        Assert.areEqual('e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855', ContentService.computeHash(''));
    }
    
    @IsTest
    static void ignoresCommentsAndSpacing() {
        Assert.areEqual('a b', ContentService.normalizeContent('a // note\n/* more\nnotes */   b\n', 'ApexClass'));
        Assert.areEqual('', ContentService.normalizeContent(null, 'ApexClass'));
    }
    
    @IsTest
    static void shortensLongContentAtALineBreak() {
        Assert.areEqual('', ContentService.getContentExcerpt(null, 10));
        Assert.areEqual('short', ContentService.getContentExcerpt('short', 10));
        Assert.areEqual('abcdef\n... [truncated]', ContentService.getContentExcerpt('abcdef\nxyz', 8));
    }
    
    @IsTest
    static void countsChangedLines() {
        Assert.isFalse(ContentService.compareDiff('a\nb', 'a\nb').hasChanges);
        
        ContentService.DiffResultDto diff = ContentService.compareDiff('a\nb', 'a\nc\nd');
        Assert.isTrue(diff.hasChanges);
        Assert.areEqual('+1 -0 ~1', diff.diffSummary);
    }
}
