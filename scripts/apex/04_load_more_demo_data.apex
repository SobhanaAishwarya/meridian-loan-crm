// Adds 60 more realistic applications (3 branches, 3 agents, 6 months of history) through the real process.
// Run after 02_load_demo_data.apex:  sf apex run --file scripts/apex/04_load_more_demo_data.apex --target-org loanorg
Map<String, Id> agentByBranch = new Map<String, Id>();
for (User u : [SELECT Id, Alias FROM User WHERE Alias IN ('rkuma', 'spate', 'kvarm')]) {
    agentByBranch.put(u.Alias == 'rkuma' ? 'Visakhapatnam' : (u.Alias == 'spate' ? 'Vijayawada' : 'Hyderabad'), u.Id);
}
List<String> branches = new List<String>{ 'Visakhapatnam', 'Vijayawada', 'Hyderabad' };

// Existing demo records follow the same branch ownership
List<Loan_Application__c> existing = [SELECT Id, Branch__c, Applicant__c FROM Loan_Application__c];
Map<Id, Applicant__c> existingApplicants = new Map<Id, Applicant__c>();
for (Loan_Application__c a : existing) {
    a.OwnerId = agentByBranch.get(a.Branch__c);
    existingApplicants.put(a.Applicant__c, new Applicant__c(Id = a.Applicant__c, OwnerId = a.OwnerId));
}
update existing;
update existingApplicants.values();

Map<String, Loan_Product__c> prod = new Map<String, Loan_Product__c>();
for (Loan_Product__c p : [SELECT Id, Product_Code__c, Interest_Rate__c, Min_Amount__c, Max_Amount__c, Max_Tenure_Months__c FROM Loan_Product__c]) prod.put(p.Product_Code__c, p);
Id rtSal = Schema.SObjectType.Applicant__c.getRecordTypeInfosByDeveloperName().get('Salaried').getRecordTypeId();
Id rtSE = Schema.SObjectType.Applicant__c.getRecordTypeInfosByDeveloperName().get('Self_Employed').getRecordTypeId();

List<String> first = new List<String>{ 'Aditya','Bhavana','Chaitanya','Deepika','Eswar','Gayathri','Hemanth','Indu','Jagadeesh','Kavya','Lokesh','Madhavi','Naveen','Pooja','Rajesh','Sravani','Tarun','Usha','Vamsi','Yamini','Akhil','Bindu','Charan','Durga','Ganesh','Haritha','Karthik','Likhitha','Manoj','Nandini' };
List<String> last = new List<String>{ 'Reddy','Naidu','Rao','Chowdary','Varma','Sharma','Kumar','Prasad','Raju','Goud','Shetty','Iyer','Menon','Patnaik','Murthy' };
List<String> employers = new List<String>{ 'Infosys Ltd','Wipro','Tech Mahindra','Accenture','Genpact','HCL Technologies','Capgemini','State Bank of India','Dr. Reddy\'s Laboratories','Aurobindo Pharma','NTPC Simhadri','Hindustan Shipyard','Andhra University','Apollo Hospitals','Indian Railways','Google India','Deloitte India','Coromandel International' };
List<String> businesses = new List<String>{ 'Sri Sai Medicals','Lakshmi Kirana Stores','Krishna Auto Spares','Venkateswara Caterers','Durga Textiles','Raghavendra Hardware','Ganesh Electricals','Annapurna Sweets','Balaji Tours and Travels','Sai Ram Dental Clinic' };
List<String> purposes = new List<String>{ 'Medical Emergency','Education','Wedding','Home Renovation','Travel','Debt Consolidation','Other' };
String L = 'ABCDEFGHJKLMNPRSTUVWXYZ';

// Target stage per new application (60 total)
List<String> targets = new List<String>();
Map<String, Integer> mix = new Map<String, Integer>{ 'DISBURSED' => 20, 'APPROVED' => 6, 'REVIEW' => 6, 'REVIEW_BM' => 2, 'DOCS' => 7,
    'DOCS_STALE' => 3, 'DOCS_REMIND' => 3, 'REJECTED_COMMITTEE' => 4, 'REJECTED_POLICY' => 5, 'DRAFT' => 4 };
for (String t : mix.keySet()) for (Integer i = 0; i < mix.get(t); i++) targets.add(t);

List<Applicant__c> applicants = new List<Applicant__c>();
List<Loan_Application__c> apps = new List<Loan_Application__c>();
for (Integer i = 0; i < targets.size(); i++) {
    String t = targets[i];
    Boolean selfEmployed = Math.mod(i, 4) == 1;
    Boolean policyFail = t == 'REJECTED_POLICY';
    Boolean review = Math.mod(i, 7) == 3 && !policyFail;
    Integer income = selfEmployed ? 90000 + Math.mod(i * 37, 16) * 15000 : 45000 + Math.mod(i * 53, 20) * 12000;
    Integer score = policyFail ? 590 + Math.mod(i * 11, 55) : (review ? 690 + Math.mod(i, 40) : 760 + Math.mod(i * 13, 85));
    Integer age = 25 + Math.mod(i * 7, 22);
    String branch = branches[Math.mod(i, 3)];
    String name = first[Math.mod(i, first.size())] + ' ' + last[Math.mod(i * 3 + 1, last.size())];
    applicants.add(new Applicant__c(
        RecordTypeId = selfEmployed ? rtSE : rtSal, Name = name,
        PAN__c = String.valueOf(L.charAt(Math.mod(i, 23))).left(0) + L.substring(Math.mod(i, 23), Math.mod(i, 23) + 1) + L.substring(Math.mod(i * 5, 23), Math.mod(i * 5, 23) + 1)
            + 'Q' + 'P' + name.left(1).toUpperCase() + String.valueOf(5000 + i) + L.substring(Math.mod(i * 7, 23), Math.mod(i * 7, 23) + 1),
        Mobile__c = String.valueOf(9000000000L + Math.mod(i * 7919L, 999999999L)),
        Email__c = name.toLowerCase().replace(' ', '.') + i + '@example.com',
        City__c = branch, Date_of_Birth__c = Date.today().addYears(-age).addDays(-Math.mod(i * 17, 300)),
        Monthly_Income__c = income, Credit_Score__c = score,
        Employer_Name__c = selfEmployed ? null : employers[Math.mod(i, employers.size())],
        Business_Name__c = selfEmployed ? businesses[Math.mod(i, businesses.size())] : null,
        Years_In_Business__c = selfEmployed ? 3 + Math.mod(i, 12) : null,
        OwnerId = agentByBranch.get(branch)));

    // Product and an affordable amount (EMI about 15-35% of income), rounded to 10,000
    String code = selfEmployed ? 'PL-SE-BIZ' : (Math.mod(i, 5) == 0 ? 'PL-MED-EXP' : (income >= 150000 ? 'PL-SAL-PRM' : 'PL-SAL-STD'));
    Loan_Product__c p = prod.get(code);
    Integer tenure = Math.min(p.Max_Tenure_Months__c.intValue(), 12 * (1 + Math.mod(i, 5)));
    Decimal targetEmi = income * (0.15 + Math.mod(i, 5) * 0.05);
    Decimal emiPerLakh = EmiCalculator.calculateEmi(100000, p.Interest_Rate__c, tenure);
    Decimal amount = Math.floor(targetEmi / emiPerLakh * 100000 / 10000) * 10000;
    amount = Math.max(p.Min_Amount__c, Math.min(p.Max_Amount__c, amount));
    if (t == 'REVIEW_BM') amount = Math.max(amount, 1200000);
    apps.add(new Loan_Application__c(Loan_Product__c = p.Id, Loan_Amount__c = amount, Tenure_Months__c = tenure,
        Purpose__c = code == 'PL-MED-EXP' ? 'Medical Emergency' : purposes[Math.mod(i * 3, purposes.size())],
        Branch__c = branch, Stage__c = 'Draft', OwnerId = agentByBranch.get(branch)));
}
insert applicants;
for (Integer i = 0; i < apps.size(); i++) apps[i].Applicant__c = applicants[i].Id;
insert apps;

// Move through the process exactly as users would
Map<Id, Loan_Application__c> scored = new Map<Id, Loan_Application__c>([SELECT Id, Eligibility_Status__c, Eligibility_Notes__c FROM Loan_Application__c WHERE Id IN :apps]);
Map<Id, String> targetById = new Map<Id, String>();
List<Loan_Application__c> step = new List<Loan_Application__c>();
for (Integer i = 0; i < apps.size(); i++) {
    String t = targets[i];
    Loan_Application__c s = scored.get(apps[i].Id);
    // Anything the engine finds Not Eligible is rejected on policy, whatever the plan said
    if (t == 'REJECTED_POLICY' || (s.Eligibility_Status__c == 'Not Eligible' && t != 'DRAFT')) {
        t = 'REJECTED_POLICY';
        String n = s.Eligibility_Notes__c == null ? '' : s.Eligibility_Notes__c;
        String reason = n.contains('FAIL  Credit') ? 'Low Credit Score' : (n.contains('FAIL  EMI') ? 'High EMI Burden' : (n.contains('FAIL  Age') ? 'Age Criteria Not Met' : 'Insufficient Income'));
        step.add(new Loan_Application__c(Id = apps[i].Id, Stage__c = 'Rejected', Rejection_Reason__c = reason));
    } else if (t != 'DRAFT') {
        step.add(new Loan_Application__c(Id = apps[i].Id, Stage__c = 'Documents Pending'));
    }
    targetById.put(apps[i].Id, t);
}
update step;

Set<String> verified = new Set<String>{ 'REVIEW', 'REVIEW_BM', 'APPROVED', 'DISBURSED', 'REJECTED_COMMITTEE' };
Map<Id, Integer> seen = new Map<Id, Integer>();
List<Loan_Document__c> docs = [SELECT Id, Loan_Application__c FROM Loan_Document__c WHERE Loan_Application__c IN :apps ORDER BY Loan_Application__c, Document_Type__c];
for (Loan_Document__c d : docs) {
    String t = targetById.get(d.Loan_Application__c);
    Integer n = seen.containsKey(d.Loan_Application__c) ? seen.get(d.Loan_Application__c) + 1 : 0;
    seen.put(d.Loan_Application__c, n);
    if (verified.contains(t)) d.Status__c = 'Verified';
    else if (t == 'DOCS') d.Status__c = n < 2 ? 'Verified' : (n == 2 ? 'Received' : 'Pending');
    else d.Status__c = n == 0 ? 'Received' : 'Pending';
}
update docs;

List<Approval.ProcessSubmitRequest> submits = new List<Approval.ProcessSubmitRequest>();
for (Id appId : targetById.keySet()) {
    if (verified.contains(targetById.get(appId))) {
        Approval.ProcessSubmitRequest r = new Approval.ProcessSubmitRequest();
        r.setObjectId(appId);
        r.setComments('Documents verified at branch. Submitting for credit review.');
        submits.add(r);
    }
}
Approval.process(submits);
for (Integer round = 1; round <= 2; round++) {
    List<Approval.ProcessWorkitemRequest> decisions = new List<Approval.ProcessWorkitemRequest>();
    for (ProcessInstanceWorkitem w : [SELECT Id, ProcessInstance.TargetObjectId FROM ProcessInstanceWorkitem WHERE ProcessInstance.TargetObjectId IN :apps]) {
        String t = targetById.get(w.ProcessInstance.TargetObjectId);
        Boolean act = (round == 1 && (t == 'REVIEW_BM' || t == 'APPROVED' || t == 'DISBURSED' || t == 'REJECTED_COMMITTEE'))
                   || (round == 2 && (t == 'APPROVED' || t == 'DISBURSED'));
        if (!act) continue;
        Approval.ProcessWorkitemRequest d = new Approval.ProcessWorkitemRequest();
        d.setWorkitemId(w.Id);
        d.setAction(t == 'REJECTED_COMMITTEE' ? 'Reject' : 'Approve');
        d.setComments(t == 'REJECTED_COMMITTEE' ? 'Multiple recent bureau enquiries and undeclared existing EMIs.' : 'Income and bureau verified. Approved.');
        decisions.add(d);
    }
    if (!decisions.isEmpty()) Approval.process(decisions);
}

// History: decisions and disbursements spread over the last 6 months, varied turnaround times
List<Loan_Application__c> hist = new List<Loan_Application__c>();
Integer k = 0;
for (Id appId : targetById.keySet()) {
    String t = targetById.get(appId);
    k++;
    Integer daysAgo = 3 + Math.mod(k * 29, 175);
    Integer tat = 1 + Math.mod(k * 5, 8);
    Loan_Application__c a = new Loan_Application__c(Id = appId);
    if (t == 'DISBURSED' || t == 'APPROVED' || t == 'REJECTED_COMMITTEE') {
        if (t == 'APPROVED') daysAgo = 1 + Math.mod(k, 6);
        a.Decision_Date__c = Date.today().addDays(-daysAgo);
        a.Submitted_Date__c = Date.today().addDays(-daysAgo - tat);
    }
    if (t == 'REJECTED_POLICY') a.Decision_Date__c = Date.today().addDays(-daysAgo);
    if (t == 'DISBURSED') { a.Stage__c = 'Disbursed'; a.Disbursement_Date__c = Date.today().addDays(-daysAgo + 1); }
    if (t == 'REVIEW' || t == 'REVIEW_BM') { a.Submitted_Date__c = Date.today().addDays(-tat); a.Last_Stage_Change__c = a.Submitted_Date__c; }
    if (t == 'DOCS_STALE') a.Last_Stage_Change__c = Date.today().addDays(-8 - Math.mod(k, 4));
    if (t == 'DOCS_REMIND') a.Last_Stage_Change__c = Date.today().addDays(-3);
    if (t == 'DOCS') a.Last_Stage_Change__c = Date.today().addDays(-1 - Math.mod(k, 2));
    hist.add(a);
}
update hist;

// A few more co-applicants / guarantors
List<Loan_Party__c> parties = new List<Loan_Party__c>();
for (Integer i = 0; i < 6; i++) {
    parties.add(new Loan_Party__c(Loan_Application__c = apps[i * 9].Id, Applicant__c = applicants[i * 9 + 1].Id,
        Role__c = Math.mod(i, 2) == 0 ? 'Co-Applicant' : 'Guarantor', Relationship__c = Math.mod(i, 2) == 0 ? 'Spouse' : 'Parent'));
}
insert parties;

// Run the nightly escalation now so the SLA dashboard has data
Database.executeBatch(new StaleApplicationBatch(), 200);
System.debug('MORE DATA: ' + JSON.serialize([SELECT Stage__c s, COUNT(Id) c, SUM(Loan_Amount__c) amt FROM Loan_Application__c GROUP BY Stage__c]));
