// Creates the four persona users (Salesforce Platform licence) and puts the admin at the top of the role hierarchy.
// Run: sf apex run --file scripts/apex/01_create_demo_users.apex --target-org loanorg
Map<String, Id> roles = new Map<String, Id>();
for (UserRole r : [SELECT Id, DeveloperName FROM UserRole]) roles.put(r.DeveloperName, r.Id);
Id platformProfile = [SELECT Id FROM Profile WHERE Name = 'Standard Platform User' LIMIT 1].Id;
String suffix = UserInfo.getOrganizationId().left(15).toLowerCase();
String email = UserInfo.getUserEmail();

List<List<String>> personas = new List<List<String>>{
    // first, last, alias, role, permission set (or PSG)
    new List<String>{ 'Ravi', 'Kumar', 'rkuma', 'Loan_Sales_Agent', 'Loan_Sales_Agent' },
    new List<String>{ 'Priya', 'Sharma', 'pshar', 'Credit_Officer', 'Credit_Officer' },
    new List<String>{ 'Arjun', 'Reddy', 'aredd', 'Branch_Manager', 'Branch_Manager' },
    new List<String>{ 'Meena', 'Iyer', 'miyer', 'Risk_Analyst', 'Risk_Analyst' },
    new List<String>{ 'Sneha', 'Patel', 'spate', 'Loan_Sales_Agent', 'Loan_Sales_Agent' },
    new List<String>{ 'Kiran', 'Varma', 'kvarm', 'Loan_Sales_Agent', 'Loan_Sales_Agent' }
};
Database.DMLOptions opts = new Database.DMLOptions();
opts.EmailHeader.triggerUserEmail = false;

List<User> users = new List<User>();
for (List<String> p : personas) {
    String uname = (p[0] + '.' + p[1] + '@meridian-' + suffix + '.demo').toLowerCase();
    if ([SELECT COUNT() FROM User WHERE Username = :uname] > 0) continue;
    User u = new User(FirstName = p[0], LastName = p[1], Alias = p[2], Username = uname, Email = email,
        ProfileId = platformProfile, UserRoleId = roles.get(p[3]), Title = p[3].replace('_', ' '),
        CompanyName = 'Meridian National Bank', TimeZoneSidKey = 'Asia/Kolkata', LocaleSidKey = 'en_IN',
        LanguageLocaleKey = 'en_US', EmailEncodingKey = 'UTF-8',
        UserPermissionsSFContentUser = false, UserPermissionsMarketingUser = false);
    u.setOptions(opts);
    users.add(u);
}
insert users;

// Permission sets / group
Map<String, Id> ps = new Map<String, Id>();
for (PermissionSet s : [SELECT Id, Name FROM PermissionSet WHERE Name IN ('Loan_Sales_Agent','Credit_Officer','Risk_Analyst')]) ps.put(s.Name, s.Id);
Id psg = [SELECT Id FROM PermissionSetGroup WHERE DeveloperName = 'Branch_Manager' LIMIT 1].Id;
List<PermissionSetAssignment> psas = new List<PermissionSetAssignment>();
for (User u : [SELECT Id, UserRole.DeveloperName FROM User WHERE Username LIKE '%@meridian-%.demo']) {
    if ([SELECT COUNT() FROM PermissionSetAssignment WHERE AssigneeId = :u.Id AND (PermissionSet.Name IN ('Loan_Sales_Agent','Credit_Officer','Risk_Analyst') OR PermissionSetGroupId = :psg)] > 0) continue;
    if (u.UserRole.DeveloperName == 'Branch_Manager') psas.add(new PermissionSetAssignment(AssigneeId = u.Id, PermissionSetGroupId = psg));
    else psas.add(new PermissionSetAssignment(AssigneeId = u.Id, PermissionSetId = ps.get(u.UserRole.DeveloperName)));
}
insert psas;

// Admin becomes Head of Retail Lending (sees all applications through the hierarchy)
update new User(Id = UserInfo.getUserId(), UserRoleId = roles.get('Head_of_Retail_Lending'));
System.debug('Created users: ' + users.size() + ', assignments: ' + psas.size());
