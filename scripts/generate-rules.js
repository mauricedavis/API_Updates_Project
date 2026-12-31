/*
 * Writes the starter rule records to force-app/main/default/customMetadata.
 * Run with: node scripts/generate-rules.js
 *
 * Source for every rule: "Apex Versioned Behavior Changes", Apex Developer Guide
 * https://developer.salesforce.com/docs/platform/apex-dev/references/apex-dev/versioned-behavior-changes.html
 */
const fs = require('fs');
const path = require('path');

const PACK = 'Salesforce_API_Changes';
const OUTPUT = path.join(__dirname, '..', 'force-app', 'main', 'default', 'customMetadata');

const RULES = [
    {
        id: 'SHARING_DEFAULT_67', label: 'Sharing enforced by default', version: 67, type: 'ApexClass',
        severity: 'High', category: 'Security', patternType: 'Regex',
        // Unindented declarations only, so inner classes are not reported.
        pattern: '(?im)^(?:global|public)\\s+(?:(?:virtual|abstract)\\s+)?class\\s+\\w+',
        description: 'This class does not say whether it follows sharing rules. From API 67.0 it will follow them, so users may see fewer records.',
        action: 'Ask a developer to add "with sharing", "without sharing" or "inherited sharing" to the class, then test as a non-admin user.'
    },
    {
        id: 'USER_MODE_DEFAULT_67', label: 'User permissions enforced by default', version: 67, type: 'All',
        severity: 'High', category: 'Security', patternType: 'Regex',
        pattern: '(?im)\\[\\s*SELECT\\s|\\bDatabase\\.(?:query|insert|update|upsert|delete)\\w*\\s*\\(|^\\s*(?:insert|update|upsert|delete)\\s+(?!as\\s)\\w',
        description: 'This code reads or saves records. From API 67.0 the running user\'s object, field and sharing permissions are enforced unless the code opts out.',
        action: 'It will still compile, so test it as a non-admin user. A developer can set USER_MODE or SYSTEM_MODE explicitly.'
    },
    {
        id: 'SECURITY_ENFORCED_67', label: 'WITH SECURITY_ENFORCED removed', version: 67, type: 'All',
        severity: 'Critical', category: 'DeprecatedAPI', patternType: 'Contains',
        pattern: 'WITH SECURITY_ENFORCED',
        description: 'WITH SECURITY_ENFORCED was removed in API 67.0, so this code will not compile.',
        action: 'Ask a developer to replace it with WITH USER_MODE before upgrading.'
    },
    {
        id: 'ABSTRACT_OVERRIDE_ACCESS_65', label: 'Access modifier now required', version: 65, type: 'ApexClass',
        severity: 'Critical', category: 'ApiVersionRisk', patternType: 'Regex',
        pattern: '(?im)^\\s*(?:abstract|override)\\s+(?!class|public|protected|global|with|inherited)\\w',
        description: 'From API 65.0, abstract and override methods must be marked protected, public or global. This code will not compile.',
        action: 'Ask a developer to add the access modifier to the method.'
    },
    {
        id: 'JSON_EXCEPTION_63', label: 'Exceptions cannot be serialized', version: 63, type: 'All',
        severity: 'Medium', category: 'ApiVersionRisk', patternType: 'Regex',
        pattern: '(?i)JSON\\.serialize(?:Pretty)?\\(\\s*(?:e|ex|exc|err|error|exception)\\s*[,)]',
        description: 'This code may convert an exception to JSON. From API 63.0 that fails for most exception types.',
        action: 'Serialize the exception message and stack trace instead of the exception itself.'
    },
    {
        id: 'BASE_URL_59', label: 'getSalesforceBaseUrl removed', version: 59, type: 'All',
        severity: 'Critical', category: 'DeprecatedAPI', patternType: 'Contains',
        pattern: 'getSalesforceBaseUrl',
        description: 'URL.getSalesforceBaseUrl() was removed in API 59.0, so this code will not compile.',
        action: 'Replace it with URL.getOrgDomainUrl() or URL.getCurrentRequestUrl().'
    },
    {
        id: 'STRING_FORMAT_51', label: 'String.format quote handling', version: 51, type: 'All',
        severity: 'Low', category: 'ApiVersionRisk', patternType: 'Contains',
        pattern: 'String.format(',
        description: 'String.format() treats single quotes differently from API 51.0.',
        action: 'Check text produced by String.format() if it contains apostrophes or quotes.'
    },
    {
        id: 'PAGE_CONTENT_34', label: 'Page content counts as a callout', version: 34, type: 'All',
        severity: 'Medium', category: 'ApiVersionRisk', patternType: 'Regex',
        pattern: '(?i)\\.getContent(?:AsPDF)?\\s*\\(\\s*\\)',
        description: 'From API 34.0, PageReference getContent() and getContentAsPDF() count as callouts and fail inside test methods.',
        action: 'Test any PDF or page generation, and skip those calls in Apex tests.'
    },
    {
        id: 'INSTANCEOF_NULL_32', label: 'instanceof with empty values', version: 32, type: 'All',
        severity: 'Low', category: 'ApiVersionRisk', patternType: 'Regex',
        pattern: '(?i)\\binstanceof\\b',
        description: 'From API 32.0, instanceof returns false for an empty (null) value. It used to return true.',
        action: 'Ask a developer to check how empty values are handled.'
    },
    {
        id: 'TEST_DATA_24', label: 'Tests no longer see org data', version: 24, type: 'ApexClass',
        severity: 'Medium', category: 'ApiVersionRisk', patternType: 'Regex',
        pattern: '(?i)@isTest\\b(?!\\s*\\([^)]*SeeAllData\\s*=\\s*true)|\\btestMethod\\b',
        description: 'From API 24.0, tests cannot see existing org records by default, so older tests may fail.',
        action: 'Run this test after upgrading, and have it create its own records if it fails.'
    }
];

const escapeXml = (text) => String(text)
    .replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');

const value = (field, type, content) => `    <values>
        <field>${field}</field>
        <value xsi:type="xsd:${type}">${escapeXml(content)}</value>
    </values>`;

const record = (label, values) => `<?xml version="1.0" encoding="UTF-8"?>
<CustomMetadata xmlns="http://soap.sforce.com/2006/04/metadata" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xmlns:xsd="http://www.w3.org/2001/XMLSchema">
    <label>${escapeXml(label)}</label>
    <protected>false</protected>
${values.join('\n')}
</CustomMetadata>
`;

fs.mkdirSync(OUTPUT, { recursive: true });

fs.writeFileSync(path.join(OUTPUT, `RulePack.${PACK}.md-meta.xml`), record('Salesforce API Changes', [
    value('AppliesToTypes__c', 'string', 'ApexClass,ApexTrigger,ApexPage,ApexComponent'),
    value('Enabled__c', 'boolean', true),
    value('Version__c', 'string', '1.0')
]));

for (const rule of RULES) {
    if (rule.label.length > 40 || rule.description.length > 255 || rule.id.length > 40) {
        throw new Error(`${rule.id} is too long for its Salesforce field`);
    }
    fs.writeFileSync(path.join(OUTPUT, `Rule.${rule.id}.md-meta.xml`), record(rule.label, [
        value('AppliesToType__c', 'string', rule.type),
        value('Blocking__c', 'boolean', false),
        value('Category__c', 'string', rule.category),
        value('ChangedInVersion__c', 'double', rule.version.toFixed(1)),
        value('Description__c', 'string', rule.description),
        value('Pack__c', 'string', PACK),
        value('PatternType__c', 'string', rule.patternType),
        value('Pattern__c', 'string', rule.pattern),
        value('RuleId__c', 'string', rule.id),
        value('Severity__c', 'string', rule.severity),
        value('SuggestedAction__c', 'string', rule.action)
    ]));
}

console.log(`Wrote ${RULES.length} rules to ${OUTPUT}`);
