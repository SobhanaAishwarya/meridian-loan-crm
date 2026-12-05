/** Builds valid test records for all Meridian Loan CRM tests. */
@IsTest
public class TestDataFactory {

    // Random start: @TestSetup and each test method run in separate transactions, so a fixed
    // start would generate the same (unique) PAN twice.
    private static Integer panCounter = Math.mod(Math.abs(Crypto.getRandomInteger()), 9000);

    public static Loan_Product__c createProduct(Boolean doInsert) {
        Loan_Product__c p = new Loan_Product__c(
            Name = 'Salaried Personal Loan',
            Product_Code__c = 'PL-TEST-' + Crypto.getRandomInteger(),
            Interest_Rate__c = 11,
            Min_Amount__c = 50000,
            Max_Amount__c = 2500000,
            Max_Tenure_Months__c = 60,
            Active__c = true
        );
        if (doInsert) {
            insert p;
        }
        return p;
    }

    public static String nextPan() {
        panCounter++;
        return 'ABCDE' + String.valueOf(panCounter).leftPad(4, '0') + 'F';
    }

    public static Applicant__c buildApplicant(String recordTypeDevName, Decimal income, Decimal creditScore, Integer ageYears) {
        Id rtId = Schema.SObjectType.Applicant__c.getRecordTypeInfosByDeveloperName().get(recordTypeDevName).getRecordTypeId();
        Applicant__c a = new Applicant__c(
            Name = 'Test Applicant ' + panCounter,
            RecordTypeId = rtId,
            PAN__c = nextPan(),
            Mobile__c = '9876543210',
            Email__c = 'applicant' + panCounter + '@example.com',
            City__c = 'Visakhapatnam',
            Date_of_Birth__c = Date.today().addYears(-ageYears).addDays(-10),
            Monthly_Income__c = income,
            Credit_Score__c = creditScore
        );
        if (recordTypeDevName == 'Self_Employed') {
            a.Business_Name__c = 'Sri Lakshmi Traders';
            a.Years_In_Business__c = 5;
        } else {
            a.Employer_Name__c = 'Infosys Ltd';
        }
        return a;
    }

    /** A strong salaried applicant: income 1,00,000, CIBIL 800, age 30. */
    public static Applicant__c createGoodApplicant() {
        Applicant__c a = buildApplicant('Salaried', 100000, 800, 30);
        insert a;
        return a;
    }

    public static Loan_Application__c buildApplication(Id applicantId, Id productId, Decimal amount, Integer tenure) {
        return new Loan_Application__c(
            Applicant__c = applicantId,
            Loan_Product__c = productId,
            Loan_Amount__c = amount,
            Tenure_Months__c = tenure,
            Branch__c = 'Visakhapatnam',
            Purpose__c = 'Medical Emergency',
            Stage__c = 'Draft'
        );
    }

    public static List<Loan_Document__c> createDocuments(Id applicationId, Integer count, String status) {
        List<String> types = new List<String>{ 'PAN Card', 'Aadhaar Card', 'Bank Statement (6 Months)', 'Salary Slips (3 Months)' };
        List<Loan_Document__c> docs = new List<Loan_Document__c>();
        for (Integer i = 0; i < count; i++) {
            docs.add(new Loan_Document__c(
                Loan_Application__c = applicationId,
                Document_Type__c = types[Math.mod(i, types.size())],
                Status__c = status
            ));
        }
        insert docs;
        return docs;
    }

    /** A Standard User with one Meridian permission set, e.g. Loan_Sales_Agent. */
    public static User createUserWithPermissionSet(String permissionSetName) {
        User u = createUserWithoutLoanAccess();
        PermissionSet ps = [SELECT Id FROM PermissionSet WHERE Name = :permissionSetName LIMIT 1];
        insert new PermissionSetAssignment(AssigneeId = u.Id, PermissionSetId = ps.Id);
        return u;
    }

    public static User createUserWithoutLoanAccess() {
        Profile p = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        String unique = String.valueOf(Crypto.getRandomInteger()).replace('-', '');
        User u = new User(
            Alias = 'nolo' + unique.left(4),
            Email = 'noaccess' + unique + '@example.com',
            EmailEncodingKey = 'UTF-8',
            LastName = 'NoAccess',
            LanguageLocaleKey = 'en_US',
            LocaleSidKey = 'en_IN',
            ProfileId = p.Id,
            TimeZoneSidKey = 'Asia/Kolkata',
            Username = 'noaccess' + unique + '@meridian-test.com'
        );
        insert u;
        return u;
    }
}
