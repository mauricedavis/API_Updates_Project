@IsTest
private class InventoryServiceTest {
    
    // Component records cannot be created in a test, so these use a class that ships with the app.
    private static final String CLASS_NAME = 'AccessService';
    private static final Decimal ABOVE_ALL = 99.0;
    private static final Decimal BELOW_ALL = 1.0;
    
    private static Set<String> namesOf(List<InventoryService.ArtifactDto> artifacts) {
        Set<String> names = new Set<String>();
        for (InventoryService.ArtifactDto artifact : artifacts) {
            names.add(artifact.fullName);
        }
        return names;
    }
    
    @IsTest
    static void findsComponentsThatMatchTheFilter() {
        InventoryService.InventoryResultDto result = ApiVersionUpdaterController.queryArtifacts(
            '{"types":["ApexClass"],"namespacePolicy":"CustomOnly","searchText":"' + CLASS_NAME + '","minApiVersion":1,"maxApiVersion":99,"pageSize":5000}'
        );
        Assert.isTrue(namesOf(result.artifacts).contains(CLASS_NAME));
        Assert.areEqual(result.artifacts.size(), result.countsByType.get('ApexClass'));
        for (InventoryService.ArtifactDto artifact : result.artifacts) {
            Assert.isTrue(artifact.fullName.containsIgnoreCase(CLASS_NAME), artifact.fullName);
            Assert.isFalse(artifact.isManaged);
        }
    }
    
    @IsTest
    static void searchesEveryTypeWhenNoneIsChosen() {
        InventoryService.InventoryResultDto result = ApiVersionUpdaterController.queryArtifacts('{}');
        Assert.areEqual(new Set<String>{ 'ApexClass', 'ApexTrigger', 'ApexPage', 'ApexComponent' }, result.countsByType.keySet());
        Assert.areEqual(result.artifacts.size(), result.totalCount);
    }
    
    @IsTest
    static void searchTextCannotChangeTheQuery() {
        InventoryService.InventoryResultDto result = ApiVersionUpdaterController.queryArtifacts(
            JSON.serialize(new Map<String, Object>{ 'types' => new List<String>{ 'ApexClass' }, 'searchText' => '\' OR Name != \'' })
        );
        Assert.areEqual(0, result.totalCount);
    }
    
    @IsTest
    static void packageFilterReturnsOnlyPackageComponents() {
        InventoryService.InventoryResultDto result = ApiVersionUpdaterController.queryArtifacts('{"namespacePolicy":"PackageOnly"}');
        for (InventoryService.ArtifactDto artifact : result.artifacts) {
            Assert.isTrue(artifact.isManaged, artifact.fullName);
        }
    }
    
    @IsTest
    static void measuresComponentsAgainstTheTarget() {
        InventoryService.ComplianceMetricsDto allBehind = ApiVersionUpdaterController.getComplianceMetrics(ABOVE_ALL, 'CustomOnly');
        Assert.isTrue(allBehind.totalComponents > 0);
        Assert.areEqual(allBehind.totalComponents, allBehind.nonCompliantComponents);
        Assert.areEqual(0.0, allBehind.compliancePercentage);
        Assert.areEqual((ABOVE_ALL - allBehind.oldestVersion).intValue(), allBehind.versionsToUpgrade);
        
        InventoryService.ComplianceMetricsDto allCurrent = ApiVersionUpdaterController.getComplianceMetrics(BELOW_ALL, 'All');
        Assert.areEqual(allCurrent.totalComponents, allCurrent.compliantComponents);
        Assert.areEqual(100.0, allCurrent.compliancePercentage);
        
        Assert.isNotNull(ApiVersionUpdaterController.getComplianceMetrics(ABOVE_ALL, 'PackageOnly').byType.get('ApexClass'));
    }
    
    @IsTest
    static void listsComponentsBelowTheTarget() {
        InventoryService.NonCompliantComponentsDto behind = ApiVersionUpdaterController.getNonCompliantComponents(ABOVE_ALL, 'CustomOnly');
        Assert.isTrue(behind.countByType.get('ApexClass') > 0);
        Assert.areEqual(0, ApiVersionUpdaterController.getNonCompliantComponents(BELOW_ALL, 'All').totalCount);
        Assert.areEqual(0, ApiVersionUpdaterController.getNonCompliantComponents(BELOW_ALL, 'PackageOnly').totalCount);
    }
    
    @IsTest
    static void countsComponentsByVersion() {
        Integer counted = 0;
        for (Integer count : ApiVersionUpdaterController.getVersionDistribution('ApexClass').values()) {
            counted += count;
        }
        Assert.areEqual(ApiVersionUpdaterController.getInventoryCounts().get('ApexClass'), counted);
        
        Assert.areEqual(
            ApiVersionUpdaterController.getVersionDistribution('ApexClass'),
            ApiVersionUpdaterController.getVersionDistributionAllTypes('CustomOnly').get('ApexClass')
        );
        Assert.areEqual(4, ApiVersionUpdaterController.getVersionDistributionAllTypes('PackageOnly').size());
    }
    
    @IsTest
    static void showsOneComponent() {
        ApexClass cls = [SELECT Id, ApiVersion FROM ApexClass WHERE Name = :CLASS_NAME AND NamespacePrefix = null];
        InventoryService.ArtifactDto details = ApiVersionUpdaterController.getArtifactDetails(cls.Id, 'ApexClass');
        Assert.areEqual(CLASS_NAME, details.fullName);
        Assert.areEqual(cls.ApiVersion, details.apiVersion);
        
        try {
            ApiVersionUpdaterController.getArtifactDetails(cls.Id, 'Flow');
            Assert.fail('Expected an exception');
        } catch (AuraHandledException e) {
            Assert.isTrue(e.getMessage().contains('Unsupported artifact type'), e.getMessage());
        }
    }
}
