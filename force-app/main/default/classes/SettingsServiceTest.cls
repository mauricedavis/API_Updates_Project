@IsTest
private class SettingsServiceTest {
    
    private class UnavailableApi implements HttpCalloutMock {
        public HttpResponse respond(HttpRequest req) {
            HttpResponse res = new HttpResponse();
            res.setStatusCode(503);
            res.setBody('');
            return res;
        }
    }
    
    private static void assertRejected(SettingsService.SettingsDto settings, String expectedMessage) {
        try {
            ApiVersionUpdaterController.saveSettings(JSON.serialize(settings));
            Assert.fail('Expected an exception');
        } catch (AuraHandledException e) {
            Assert.isTrue(e.getMessage().contains(expectedMessage), e.getMessage());
        }
    }
    
    @IsTest
    static void targetsTheLatestVersionWithBackupsOnByDefault() {
        Test.setMock(HttpCalloutMock.class, new ToolingApiMock());
        SettingsService.SettingsDto settings = ApiVersionUpdaterController.getSettings();
        Assert.areEqual('68.0', settings.targetApiVersion);
        Assert.areEqual(settings.targetApiVersion, ApiVersionUpdaterController.getAvailableApiVersions()[0]);
        Assert.isTrue(settings.enableRollbackStorage);
        Assert.areEqual(4, ApiVersionUpdaterController.getSupportedComponentTypes().size());
    }
    
    @IsTest
    static void usesAFixedVersionWhenTheApiIsUnavailable() {
        Test.setMock(HttpCalloutMock.class, new UnavailableApi());
        Assert.areEqual('65.0', ApiVersionUpdaterController.getSettings().targetApiVersion);
    }
    
    @IsTest
    static void savedChoicesReplaceTheDefaults() {
        Assert.areEqual(6, SettingsService.getMaxVersionJump());
        SettingsService.SettingsDto settings = new SettingsService.SettingsDto();
        settings.targetApiVersion = '66.0';
        settings.maxDeltaPerDeploy = 3;
        settings.enableRollbackStorage = false;
        ApiVersionUpdaterController.saveSettings(JSON.serialize(settings));
        
        Assert.areEqual('66.0', ApiVersionUpdaterController.getSettings().targetApiVersion);
        Assert.isFalse(ApiVersionUpdaterController.getSettings().enableRollbackStorage);
        Assert.areEqual(3, SettingsService.getMaxVersionJump());
    }
    
    @IsTest
    static void invalidSettingsAreRejected() {
        SettingsService.SettingsDto settings = new SettingsService.SettingsDto();
        assertRejected(settings, 'Target API version is required');
        settings.targetApiVersion = 'latest';
        assertRejected(settings, 'Invalid target API version');
        settings.targetApiVersion = '20.0';
        assertRejected(settings, '30.0 or higher');
        settings.targetApiVersion = '66.0';
        settings.scopePolicy = 'Other';
        assertRejected(settings, 'Invalid scope policy');
        settings.scopePolicy = 'All';
        settings.incrementPolicy = 'Other';
        assertRejected(settings, 'Invalid increment policy');
        settings.includedTypes = new List<String>{ 'Flow' };
        assertRejected(settings, 'Invalid component type');
        settings.includedTypes = new List<String>();
        assertRejected(settings, 'At least one component type');
    }
}
