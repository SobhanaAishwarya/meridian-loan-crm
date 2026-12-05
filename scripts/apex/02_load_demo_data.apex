// Loads realistic demo data by pushing records through the REAL process (flows, trigger, approval process),
// so every stage, report and dashboard has meaningful data.
// Run: sf apex run --file scripts/apex/02_load_demo_data.apex --target-org loanorg
Id agentId = [SELECT Id FROM User WHERE Alias = 'rkuma' LIMIT 1].Id;
Map<String, Id> rt = new Map<String, Id>{
    'S' => Schema.SObjectType.Applicant__c.getRecordTypeInfosByDeveloperName().get('Salaried').getRecordTypeId(),
    'SE' => Schema.SObjectType.Applicant__c.getRecordTypeInfosByDeveloperName().get('Self_Employed').getRecordTypeId()
};

// ---------- 1. Products (upsert on the external ID, like a nightly sync from core banking) ----------
List<Loan_Product__c> products = new List<Loan_Product__c>{
    new Loan_Product__c(Product_Code__c = 'PL-SAL-STD', Name = 'Salaried Personal Loan - Standard', Interest_Rate__c = 11.5, Min_Amount__c = 50000, Max_Amount__c = 2500000, Max_Tenure_Months__c = 60, Processing_Fee__c = 1.5, Active__c = true),
    new Loan_Product__c(Product_Code__c = 'PL-SAL-PRM', Name = 'Salaried Personal Loan - Premier', Interest_Rate__c = 10.25, Min_Amount__c = 100000, Max_Amount__c = 4000000, Max_Tenure_Months__c = 72, Processing_Fee__c = 1, Active__c = true),
    new Loan_Product__c(Product_Code__c = 'PL-SE-BIZ', Name = 'Self-Employed Personal Loan', Interest_Rate__c = 13.5, Min_Amount__c = 100000, Max_Amount__c = 2000000, Max_Tenure_Months__c = 48, Processing_Fee__c = 2, Active__c = true),
    new Loan_Product__c(Product_Code__c = 'PL-MED-EXP', Name = 'Medical Emergency Express Loan', Interest_Rate__c = 12, Min_Amount__c = 25000, Max_Amount__c = 500000, Max_Tenure_Months__c = 36, Processing_Fee__c = 0.5, Active__c = true),
    new Loan_Product__c(Product_Code__c = 'PL-FEST-2025', Name = 'Festive Offer 2025 (Discontinued)', Interest_Rate__c = 9.99, Min_Amount__c = 50000, Max_Amount__c = 1000000, Max_Tenure_Months__c = 36, Processing_Fee__c = 0, Active__c = false)
};
upsert products Product_Code__c;
Map<String, Id> prod = new Map<String, Id>();
for (Loan_Product__c p : products) prod.put(p.Product_Code__c, p.Id);

// ---------- 2. Applicants ----------
// type, name, PAN, mobile, city, age, income, CIBIL (null = not pulled yet), employer/business, years in business
List<List<Object>> people = new List<List<Object>>{
    new List<Object>{ 'S',  'Sai Teja Varma',        'ABCPV1234K', '9848012345', 'Visakhapatnam', 29, 85000,  790,  'Infosys Ltd', null },
    new List<Object>{ 'S',  'Lakshmi Prasanna Devi', 'BKLPD5521M', '9866023456', 'Vijayawada',    34, 120000, 812,  'Tata Consultancy Services', null },
    new List<Object>{ 'S',  'Mohammed Irfan',        'CQWPI8812L', '9701034567', 'Hyderabad',     41, 165000, 768,  'Deloitte India', null },
    new List<Object>{ 'S',  'Harika Reddy',          'DRTPR4410A', '9963045678', 'Hyderabad',     26, 52000,  705,  'Cognizant', null },
    new List<Object>{ 'S',  'Venkata Ramana Rao',    'EPLPR9031C', '9440056789', 'Visakhapatnam', 57, 98000,  760,  'Vizag Steel Plant', null },
    new List<Object>{ 'S',  'Divya Sri Kolli',       'FMNPK2207D', '9550067890', 'Vijayawada',    31, 38000,  640,  'Reliance Retail', null },
    new List<Object>{ 'SE', 'Srinivas Gupta',        'GHKPG7765E', '9849078901', 'Visakhapatnam', 45, 210000, 801,  'Sri Venkateswara Textiles', 12 },
    new List<Object>{ 'SE', 'Anitha Chowdary',       'HJRPC3398F', '9885089012', 'Vijayawada',    38, 140000, 775,  'Anitha Diagnostics', 6 },
    new List<Object>{ 'SE', 'Rahul Jain',            'JKLPJ6650G', '9676090123', 'Hyderabad',     33, 95000,  790,  'RJ Mobiles', 2 },
    new List<Object>{ 'S',  'Keerthana Naidu',       'KMNPN1189H', '9908001234', 'Visakhapatnam', 28, 72000,  755,  'Amazon Development Centre', null },
    new List<Object>{ 'S',  'Pavan Kalyan Rao',      'LPQPR5543J', '9010012345', 'Hyderabad',     36, 250000, 830,  'Microsoft India', null },
    new List<Object>{ 'S',  'Swathi Bandaru',        'MNRPB7712K', '9392023456', 'Vijayawada',    30, 60000,  null, 'HCL Technologies', null }
};
List<Applicant__c> applicants = new List<Applicant__c>();
for (List<Object> p : people) {
    String t = (String) p[0];
    applicants.add(new Applicant__c(
        RecordTypeId = rt.get(t), Name = (String) p[1], PAN__c = (String) p[2], Mobile__c = (String) p[3], City__c = (String) p[4],
        Email__c = ((String) p[1]).toLowerCase().replace(' ', '.') + '@example.com',
        Date_of_Birth__c = Date.today().addYears(-(Integer) p[5]).addDays(-45),
        Monthly_Income__c = (Integer) p[6], Credit_Score__c = (Integer) p[7],
        Employer_Name__c = t == 'S' ? (String) p[8] : null, Business_Name__c = t == 'SE' ? (String) p[8] : null,
        Years_In_Business__c = (Integer) p[9], OwnerId = agentId));
}
upsert applicants PAN__c;

// ---------- 3. Applications with their target stage ----------
// applicant index, product, amount, tenure, purpose, branch, target
List<List<Object>> plan = new List<List<Object>>{
    new List<Object>{ 0,  'PL-SAL-STD', 500000,  36, 'Wedding',            'Visakhapatnam', 'DISBURSED' },
    new List<Object>{ 1,  'PL-SAL-PRM', 1500000, 60, 'Home Renovation',    'Vijayawada',    'DISBURSED' },
    new List<Object>{ 2,  'PL-SAL-PRM', 2000000, 60, 'Debt Consolidation', 'Hyderabad',     'REVIEW_BM' },
    new List<Object>{ 6,  'PL-SE-BIZ',  1200000, 48, 'Other',              'Visakhapatnam', 'APPROVED' },
    new List<Object>{ 7,  'PL-SE-BIZ',  800000,  36, 'Medical Emergency',  'Vijayawada',    'REVIEW' },
    new List<Object>{ 9,  'PL-MED-EXP', 300000,  24, 'Medical Emergency',  'Visakhapatnam', 'APPROVED' },
    new List<Object>{ 10, 'PL-SAL-PRM', 3500000, 72, 'Home Renovation',    'Hyderabad',     'DOCS' },
    new List<Object>{ 3,  'PL-SAL-STD', 400000,  48, 'Education',          'Hyderabad',     'REVIEW' },
    new List<Object>{ 5,  'PL-SAL-STD', 600000,  36, 'Wedding',            'Vijayawada',    'REJECTED_POLICY' },
    new List<Object>{ 8,  'PL-SE-BIZ',  500000,  36, 'Other',              'Hyderabad',     'REJECTED_POLICY' },
    new List<Object>{ 4,  'PL-SAL-STD', 700000,  60, 'Home Renovation',    'Visakhapatnam', 'DRAFT' },
    new List<Object>{ 11, 'PL-SAL-STD', 350000,  36, 'Travel',             'Vijayawada',    'DOCS_REMIND' },
    new List<Object>{ 0,  'PL-MED-EXP', 150000,  12, 'Medical Emergency',  'Visakhapatnam', 'DOCS_STALE' },
    new List<Object>{ 9,  'PL-SAL-STD', 900000,  60, 'Education',          'Visakhapatnam', 'DOCS_STALE' },
    new List<Object>{ 2,  'PL-SAL-STD', 250000,  24, 'Travel',             'Hyderabad',     'REJECTED_COMMITTEE' },
    new List<Object>{ 1,  'PL-MED-EXP', 200000,  18, 'Medical Emergency',  'Vijayawada',    'DISBURSED' },
    new List<Object>{ 7,  'PL-SE-BIZ',  400000,  24, 'Other',              'Vijayawada',    'DOCS_STALE' },
    new List<Object>{ 10, 'PL-SAL-STD', 1000000, 48, 'Wedding',            'Hyderabad',     'APPROVED' },
    new List<Object>{ 6,  'PL-SE-BIZ',  600000,  36, 'Debt Consolidation', 'Visakhapatnam', 'DRAFT' },
    new List<Object>{ 3,  'PL-MED-EXP', 100000,  12, 'Medical Emergency',  'Hyderabad',     'DOCS_REMIND' }
};
List<Loan_Application__c> apps = new List<Loan_Application__c>();
Map<Integer, String> target = new Map<Integer, String>();
for (Integer i = 0; i < plan.size(); i++) {
    List<Object> p = plan[i];
    apps.add(new Loan_Application__c(Applicant__c = applicants[(Integer) p[0]].Id, Loan_Product__c = prod.get((String) p[1]),
        Loan_Amount__c = (Integer) p[2], Tenure_Months__c = (Integer) p[3], Purpose__c = (String) p[4], Branch__c = (String) p[5],
        Stage__c = 'Draft', OwnerId = agentId));
    target.put(i, (String) p[6]);
}
insert apps;

// ---------- 4. Policy rejections straight from Draft ----------
Map<Id, Loan_Application__c> scored = new Map<Id, Loan_Application__c>([SELECT Id, Eligibility_Status__c, Eligibility_Notes__c FROM Loan_Application__c WHERE Id IN :apps]);
List<Loan_Application__c> upd = new List<Loan_Application__c>();
for (Integer i = 0; i < apps.size(); i++) {
    if (target.get(i) == 'REJECTED_POLICY') {
        String notes = scored.get(apps[i].Id).Eligibility_Notes__c;
        upd.add(new Loan_Application__c(Id = apps[i].Id, Stage__c = 'Rejected',
            Rejection_Reason__c = notes.contains('Credit score') && notes.contains('FAIL  Credit') ? 'Low Credit Score' : 'Insufficient Income'));
    } else if (target.get(i) != 'DRAFT') {
        upd.add(new Loan_Application__c(Id = apps[i].Id, Stage__c = 'Documents Pending')); // flow creates the checklist
    }
}
update upd;

// ---------- 5. Document verification ----------
Set<String> fullyVerified = new Set<String>{ 'REVIEW', 'REVIEW_BM', 'APPROVED', 'DISBURSED', 'REJECTED_COMMITTEE' };
Map<Id, String> targetById = new Map<Id, String>();
for (Integer i = 0; i < apps.size(); i++) targetById.put(apps[i].Id, target.get(i));
List<Loan_Document__c> docs = [SELECT Id, Loan_Application__c, Document_Type__c FROM Loan_Document__c WHERE Loan_Application__c IN :apps ORDER BY Loan_Application__c, Document_Type__c];
Map<Id, Integer> seen = new Map<Id, Integer>();
for (Loan_Document__c d : docs) {
    String t = targetById.get(d.Loan_Application__c);
    Integer n = seen.containsKey(d.Loan_Application__c) ? seen.get(d.Loan_Application__c) + 1 : 0;
    seen.put(d.Loan_Application__c, n);
    if (fullyVerified.contains(t)) {
        d.Status__c = 'Verified';
    } else if (t == 'DOCS') {
        d.Status__c = n < 2 ? 'Verified' : (n == 2 ? 'Rejected' : 'Pending');
        if (n == 2) d.Remarks__c = 'Statement is older than 6 months. Ask customer for the latest statement from net banking.';
    } else {
        d.Status__c = n == 0 ? 'Received' : 'Pending';
    }
}
update docs; // before-save flow stamps Verified On

// ---------- 6. Approval process ----------
List<Approval.ProcessSubmitRequest> submits = new List<Approval.ProcessSubmitRequest>();
for (Integer i = 0; i < apps.size(); i++) {
    if (fullyVerified.contains(target.get(i))) {
        Approval.ProcessSubmitRequest r = new Approval.ProcessSubmitRequest();
        r.setObjectId(apps[i].Id);
        r.setComments('All KYC and income documents verified. Customer requests quick disbursal.');
        submits.add(r);
    }
}
Approval.process(submits);

// Step 1 (credit officer) decisions
Set<String> approveStep1 = new Set<String>{ 'REVIEW_BM', 'APPROVED', 'DISBURSED' };
List<Approval.ProcessWorkitemRequest> decisions = new List<Approval.ProcessWorkitemRequest>();
for (ProcessInstanceWorkitem w : [SELECT Id, ProcessInstance.TargetObjectId FROM ProcessInstanceWorkitem WHERE ProcessInstance.TargetObjectId IN :apps]) {
    String t = targetById.get(w.ProcessInstance.TargetObjectId);
    if (approveStep1.contains(t) || t == 'REJECTED_COMMITTEE') {
        Approval.ProcessWorkitemRequest d = new Approval.ProcessWorkitemRequest();
        d.setWorkitemId(w.Id);
        d.setAction(t == 'REJECTED_COMMITTEE' ? 'Reject' : 'Approve');
        d.setComments(t == 'REJECTED_COMMITTEE' ? 'Existing unsecured exposure with another lender is too high; obligations not declared.' : 'Bureau report clean, income verified. Recommended.');
        decisions.add(d);
    }
}
Approval.process(decisions);

// Step 2 (branch manager) for loans above 10 lakh
decisions = new List<Approval.ProcessWorkitemRequest>();
for (ProcessInstanceWorkitem w : [SELECT Id, ProcessInstance.TargetObjectId FROM ProcessInstanceWorkitem WHERE ProcessInstance.TargetObjectId IN :apps]) {
    String t = targetById.get(w.ProcessInstance.TargetObjectId);
    if (t == 'APPROVED' || t == 'DISBURSED') {
        Approval.ProcessWorkitemRequest d = new Approval.ProcessWorkitemRequest();
        d.setWorkitemId(w.Id);
        d.setAction('Approve');
        d.setComments('Approved under branch manager authority.');
        decisions.add(d);
    }
}
if (!decisions.isEmpty()) Approval.process(decisions);

// ---------- 7. Disbursement + realistic history dates ----------
List<Loan_Application__c> finals = new List<Loan_Application__c>();
Integer k = 0;
for (Integer i = 0; i < apps.size(); i++) {
    String t = target.get(i);
    k++;
    Integer decidedDaysAgo = Math.mod(k, 5) + 2;          // 2-6 days ago
    Integer reviewDays = Math.mod(k * 3, 6) + 1;          // 1-6 days in review
    Loan_Application__c a = new Loan_Application__c(Id = apps[i].Id);
    if (t == 'DISBURSED') {
        a.Stage__c = 'Disbursed';
        a.Disbursement_Date__c = Date.today().addDays(-decidedDaysAgo + 1);
    }
    if (t == 'APPROVED' || t == 'DISBURSED' || t == 'REJECTED_COMMITTEE' || t == 'REJECTED_POLICY') {
        a.Decision_Date__c = Date.today().addDays(-decidedDaysAgo);
        if (t != 'REJECTED_POLICY') a.Submitted_Date__c = Date.today().addDays(-decidedDaysAgo - reviewDays);
    }
    if (t == 'REVIEW' || t == 'REVIEW_BM') {
        a.Submitted_Date__c = Date.today().addDays(-reviewDays);
        a.Last_Stage_Change__c = Date.today().addDays(-reviewDays);
    }
    if (t == 'DOCS_STALE') a.Last_Stage_Change__c = Date.today().addDays(-9);
    if (t == 'DOCS_REMIND') a.Last_Stage_Change__c = Date.today().addDays(-3);
    if (t == 'DOCS') a.Last_Stage_Change__c = Date.today().addDays(-2);
    finals.add(a);
}
update finals;
// Disbursement date must not precede the decision for the stage update above; fix ordering for disbursed loans
for (Loan_Application__c a : finals) if (a.Disbursement_Date__c != null && a.Decision_Date__c != null && a.Disbursement_Date__c < a.Decision_Date__c) a.Disbursement_Date__c = a.Decision_Date__c;
update finals;

// ---------- 8. Co-applicants / guarantors (junction) ----------
insert new List<Loan_Party__c>{
    new Loan_Party__c(Loan_Application__c = apps[1].Id, Applicant__c = applicants[2].Id, Role__c = 'Guarantor', Relationship__c = 'Sibling'),
    new Loan_Party__c(Loan_Application__c = apps[6].Id, Applicant__c = applicants[9].Id, Role__c = 'Co-Applicant', Relationship__c = 'Spouse'),
    new Loan_Party__c(Loan_Application__c = apps[3].Id, Applicant__c = applicants[7].Id, Role__c = 'Guarantor', Relationship__c = 'Business Partner')
};

AggregateResult[] byStage = [SELECT Stage__c s, COUNT(Id) c FROM Loan_Application__c GROUP BY Stage__c];
System.debug('DEMO DATA LOADED: ' + JSON.serialize(byStage));
