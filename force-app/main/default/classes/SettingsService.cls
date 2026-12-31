public with sharing class SettingsService {
    
    // Used until the Named Credential is set up and the org can report its own latest version.
    private static final Decimal FALLBACK_VERSION = 65.0;
    private static final Integer DEFAULT_MAX_JUMP = 6;
    
    public class SettingsDto {
        @AuraEnabled public List<String> includedTypes;
        @AuraEnabled public String scopePolicy;
        @AuraEnabled public String targetApiVersion;
        @AuraEnabled public Map<String, String> perTypeTargets;
        @AuraEnabled public String incrementPolicy;
        @AuraEnabled public Integer maxDeltaPerDeploy;
        @AuraEnabled public String baselineMode;
        @AuraEnabled public String contentRetention;
        @AuraEnabled public Boolean validateOnlyDefault;
        @AuraEnabled public String testPolicy;
        @AuraEnabled public Integer maxComponentsPerUnit;
        @AuraEnabled public Boolean enableRollbackStorage;
        
        public SettingsDto() {
            this.includedTypes = new List<String>{'ApexClass', 'ApexTrigger', 'ApexPage', 'ApexComponent'};
            this.scopePolicy = 'CustomOnly';
            this.perTypeTargets = new Map<String, String>();
            this.incrementPolicy = 'IncrementalOnly';
            this.maxDeltaPerDeploy = DEFAULT_MAX_JUMP;
            this.baselineMode = 'InstallTime';
            this.contentRetention = 'HashOnly';
            this.validateOnlyDefault = true;
            this.testPolicy = 'RunSpecifiedTests';
            this.maxComponentsPerUnit = 50;
            this.enableRollbackStorage = true;
        }
    }
    
    /** Saved settings. The target is the org's latest version until someone chooses another. */
    public static SettingsDto getSettings() {
        SettingsDto settings = readSettings();
        if (String.isBlank(settings.targetApiVersion)) {
            settings.targetApiVersion = getLatestVersion().setScale(1).toPlainString();
        }
        return settings;
    }
    
    /** Largest upgrade allowed in one step. Makes no callout, so it is safe to use before DML. */
    public static Integer getMaxVersionJump() {
        Integer maxJump = readSettings().maxDeltaPerDeploy;
        return maxJump == null || maxJump < 1 ? DEFAULT_MAX_JUMP : maxJump;
    }
    
    private static Decimal getLatestVersion() {
        Decimal latest = ToolingApiService.getLatestApiVersion();
        return latest == null ? FALLBACK_VERSION : latest;
    }
    
    private static SettingsDto readSettings() {
        List<AuditEvent__c> settingsEvents = [
            SELECT DetailsJson__c 
            FROM AuditEvent__c 
            WHERE EventType__c = 'SettingsChanged'
            ORDER BY Timestamp__c DESC 
            LIMIT 1
        ];
        
        if (settingsEvents.isEmpty()) {
            return new SettingsDto();
        }
        
        try {
            return (SettingsDto) JSON.deserialize(
                settingsEvents[0].DetailsJson__c, 
                SettingsDto.class
            );
        } catch (Exception e) {
            return new SettingsDto();
        }
    }
    
    public static SettingsDto saveSettings(String settingsJson) {
        SettingsDto settings = (SettingsDto) JSON.deserialize(settingsJson, SettingsDto.class);
        
        validateSettings(settings);
        
        AuditEvent__c event = new AuditEvent__c(
            EventType__c = 'SettingsChanged',
            Actor__c = UserInfo.getUserId(),
            Timestamp__c = Datetime.now(),
            DetailsJson__c = JSON.serialize(settings)
        );
        insert event;
        
        return settings;
    }
    
    private static void validateSettings(SettingsDto settings) {
        if (settings.includedTypes == null || settings.includedTypes.isEmpty()) {
            throw AccessService.error('At least one component type must be selected');
        }
        
        if (String.isBlank(settings.targetApiVersion)) {
            throw AccessService.error('Target API version is required');
        }
        
        Decimal targetVersion;
        try {
            targetVersion = Decimal.valueOf(settings.targetApiVersion);
        } catch (Exception e) {
            throw AccessService.error('Invalid target API version format');
        }
        
        if (targetVersion < 30.0 || targetVersion > 99.0) {
            throw AccessService.error('Target API version must be 30.0 or higher');
        }
        
        Set<String> validTypes = new Set<String>{
            'ApexClass', 'ApexTrigger', 'ApexPage', 'ApexComponent'
        };
        for (String t : settings.includedTypes) {
            if (!validTypes.contains(t)) {
                throw AccessService.error('Invalid component type: ' + t);
            }
        }
        
        Set<String> validScopes = new Set<String>{'PackageOnly', 'CustomOnly', 'All'};
        if (!validScopes.contains(settings.scopePolicy)) {
            throw AccessService.error('Invalid scope policy');
        }
        
        Set<String> validIncrementPolicies = new Set<String>{'IncrementalOnly', 'AllowJumps'};
        if (!validIncrementPolicies.contains(settings.incrementPolicy)) {
            throw AccessService.error('Invalid increment policy');
        }
    }
    
    public static List<String> getSupportedComponentTypes() {
        return new List<String>{
            'ApexClass',
            'ApexTrigger',
            'ApexPage',
            'ApexComponent'
        };
    }
    
    public static List<String> getAvailableApiVersions() {
        List<String> versions = new List<String>();
        for (Integer i = getLatestVersion().intValue(); i >= 21; i--) {
            versions.add(String.valueOf(i) + '.0');
        }
        return versions;
    }
}
