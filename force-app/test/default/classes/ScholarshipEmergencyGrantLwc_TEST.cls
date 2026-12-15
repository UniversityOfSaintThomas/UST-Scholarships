@IsTest
private class ScholarshipEmergencyGrantLwc_TEST {

    private static final String NAME_EMERGENCY = 'EG Lwc Emergency';
    private static final String NAME_EMERGENCY_ALL_EXPENSES = 'EG Lwc All Expenses';
    private static final String NAME_EMERGENCY_CLOSED = 'EG Lwc Closed';
    private static final String NAME_EMERGENCY_STATEMENT = 'EG Lwc Statement';
    private static final String NAME_STANDARD = 'EG Lwc Standard';

    private static final String EXPENSES_ON_SCHOLARSHIP = 'Groceries;Utilities;Other';

    @TestSetup
    static void setup() {
        Account testAccount = new Account(Name = 'EG Lwc Test Account');
        insert testAccount;

        insert new Contact(FirstName = 'EG', LastName = 'Student', Email = 'eg.student@test.com', AccountId = testAccount.Id);

        Id emergencyType = recordTypeId(ScholarshipAppLwcService.EMERGENCY_GRANT_RECORD_TYPE);
        insert new List<Scholarship__c>{
                // Questions 1 and 3, three offered expenses and document upload.
                new Scholarship__c(Name = NAME_EMERGENCY, RecordTypeId = emergencyType,
                        Open_Date__c = Date.today().addDays(-3), Close_Date__c = Date.today().addDays(3),
                        Question_1_Text__c = '<p>What happened?</p>', Question_3_Text__c = '<p>Tell us more.</p>',
                        Emergency_Grant_Eligible_Expenses__c = EXPENSES_ON_SCHOLARSHIP,
                        Emergency_Grant_Upload_Documents__c = true),
                // No expenses chosen on the scholarship and no document upload.
                new Scholarship__c(Name = NAME_EMERGENCY_ALL_EXPENSES, RecordTypeId = emergencyType,
                        Open_Date__c = Date.today().addDays(-3), Close_Date__c = Date.today().addDays(3),
                        Question_1_Text__c = '<p>What happened?</p>'),
                new Scholarship__c(Name = NAME_EMERGENCY_CLOSED, RecordTypeId = emergencyType,
                        Open_Date__c = Date.today().addDays(-3), Close_Date__c = Date.today().addDays(-2),
                        Question_1_Text__c = '<p>Closed question</p>'),
                new Scholarship__c(Name = NAME_EMERGENCY_STATEMENT, RecordTypeId = emergencyType,
                        Open_Date__c = Date.today().addDays(-3), Close_Date__c = Date.today().addDays(3),
                        Question_1_Text__c = '<p>What happened?</p>',
                        Completion_Statement__c = '<p>I agree to the terms.</p>'),
                new Scholarship__c(Name = NAME_STANDARD, RecordTypeId = recordTypeId('Scholarship'),
                        Open_Date__c = Date.today().addDays(-3), Close_Date__c = Date.today().addDays(3),
                        Question_1_Text__c = '<p>Standard question</p>')
        };
    }

    private static Id recordTypeId(String developerName) {
        Schema.RecordTypeInfo info = Schema.SObjectType.Scholarship__c.getRecordTypeInfosByDeveloperName().get(developerName);
        return info == null ? null : info.getRecordTypeId();
    }

    private static Scholarship__c scholarshipByName(String name) {
        return [SELECT Id, Name, Scholarship_ID__c FROM Scholarship__c WHERE Name = :name LIMIT 1];
    }

    private static Contact student() {
        return [SELECT Id FROM Contact WHERE LastName = 'Student' LIMIT 1];
    }

    private static Scholarship_Applicant__c createApplicant(Scholarship__c scholarship, Boolean confirmed) {
        Scholarship_Applicant__c applicant = new Scholarship_Applicant__c(
                Scholarship__c = scholarship.Id,
                Contact__c = student().Id,
                Confirmed_Criteria__c = confirmed
        );
        insert applicant;
        return applicant;
    }

    private static Scholarship_Applicant__c reload(Id applicantId) {
        return [
                SELECT Id, Question_1_Answer__c, Question_2_Answer__c, Question_3_Answer__c, Emergency_Grant_Eligible_Expenses__c,
                        Signature__c, Scholarship_Complete__c, Scholarship_Status__c, Scholarship_Date_Submitted__c,
                        Emergency_Grant_Meeting_Dates__c
                FROM Scholarship_Applicant__c
                WHERE Id = :applicantId
        ];
    }

    /**
     * Stores a File on the record, as lightning-file-upload does.
     *
     * @param linkedEntityId The record the file is attached to.
     * @param title The file's title.
     * @param pathOnClient The file name on the computer, which gives the file its extension.
     * @return The ContentDocument id.
     */
    private static Id createFile(Id linkedEntityId, String title, String pathOnClient) {
        ContentVersion version = new ContentVersion(
                Title = title,
                PathOnClient = pathOnClient,
                VersionData = Blob.valueOf('document content'),
                FirstPublishLocationId = linkedEntityId
        );
        insert version;
        return [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :version.Id].ContentDocumentId;
    }

    private static Boolean documentExists(Id documentId) {
        return ![SELECT Id FROM ContentDocument WHERE Id = :documentId].isEmpty();
    }

    private static String documentTitle(Id documentId) {
        return [SELECT Title FROM ContentDocument WHERE Id = :documentId].Title;
    }

    private static ScholarshipAppLwcService.AccessResult accessFor(Scholarship__c scholarship) {
        return ScholarshipAppLwcService.evaluateAccess(scholarship.Scholarship_ID__c, student().Id);
    }

    private static ScholarshipEmergencyGrantLwcController.PageData pageData(Scholarship__c scholarship) {
        return ScholarshipEmergencyGrantLwcController.buildPageData(scholarship.Scholarship_ID__c, student().Id, accessFor(scholarship));
    }

    private static ScholarshipEmergencyGrantLwcController.SaveResult save(Scholarship__c scholarship, Map<String, String> answers,
            List<String> expenses, String otherExpense) {
        return save(scholarship, answers, expenses, otherExpense, null);
    }

    private static ScholarshipEmergencyGrantLwcController.SaveResult save(Scholarship__c scholarship, Map<String, String> answers,
            List<String> expenses, String otherExpense, String signature) {
        return ScholarshipEmergencyGrantLwcController.saveAnswersForContact(
                scholarship.Scholarship_ID__c, answers, expenses, otherExpense, signature, null, student().Id, accessFor(scholarship));
    }

    private static ScholarshipEmergencyGrantLwcController.SaveResult submit(Scholarship__c scholarship, Map<String, String> answers,
            List<String> expenses, String otherExpense, String signature) {
        return ScholarshipEmergencyGrantLwcController.submitApplicationForContact(
                scholarship.Scholarship_ID__c, answers, expenses, otherExpense, signature, null, student().Id, accessFor(scholarship));
    }

    private static ScholarshipEmergencyGrantLwcController.SaveResult saveMeetingDates(Scholarship__c scholarship, List<String> meetingDates) {
        return ScholarshipEmergencyGrantLwcController.saveAnswersForContact(
                scholarship.Scholarship_ID__c, completeAnswers(), null, null, null, meetingDates, student().Id, accessFor(scholarship));
    }

    private static ScholarshipEmergencyGrantLwcController.SaveResult attach(Scholarship__c scholarship, List<Id> documentIds) {
        List<String> ids = new List<String>();
        for (Id documentId : documentIds) {
            ids.add(String.valueOf(documentId));
        }
        return ScholarshipEmergencyGrantLwcController.attachDocumentsForContact(
                scholarship.Scholarship_ID__c, ids, student().Id, accessFor(scholarship));
    }

    private static ScholarshipEmergencyGrantLwcController.SaveResult deleteDocument(Scholarship__c scholarship, Id documentId) {
        return ScholarshipEmergencyGrantLwcController.deleteDocumentForContact(
                scholarship.Scholarship_ID__c, documentId == null ? null : String.valueOf(documentId), student().Id, accessFor(scholarship));
    }

    private static Map<String, String> completeAnswers() {
        return new Map<String, String>{'1' => 'Answer one', '3' => 'Answer three'};
    }

    /**
     * Puts documents on the application as if they had been accepted earlier.
     *
     * @param applicantId The applicant record.
     * @param count How many documents to add.
     * @return The ContentDocument ids.
     */
    private static List<Id> createAcceptedDocuments(Id applicantId, Integer count) {
        List<Id> documentIds = new List<Id>();
        for (Integer i = 1; i <= count; i++) {
            documentIds.add(createFile(applicantId, ScholarshipEmergencyGrantLwcController.DOCUMENT_PREFIX + 'Existing ' + i, 'existing' + i + '.pdf'));
        }
        return documentIds;
    }

    // ---- getPageData ----

    @IsTest
    static void getPageData_unknownSid_returnsNotFound() {
        Test.startTest();
        ScholarshipEmergencyGrantLwcController.PageData data = ScholarshipEmergencyGrantLwcController.getPageData('does-not-exist');
        Test.stopTest();

        System.assertEquals(ScholarshipAppLwcService.STATUS_NOT_FOUND, data.status);
        System.assertEquals(0, data.questions.size());
    }

    @IsTest
    static void getPageData_closedScholarship_returnsClosedWithoutContent() {
        Scholarship__c scholarship = scholarshipByName(NAME_EMERGENCY_CLOSED);
        createApplicant(scholarship, true);

        Test.startTest();
        ScholarshipEmergencyGrantLwcController.PageData data = pageData(scholarship);
        Test.stopTest();

        System.assertEquals(ScholarshipAppLwcService.STATUS_CLOSED, data.status);
        System.assertEquals(NAME_EMERGENCY_CLOSED, data.scholarshipName);
        System.assertEquals(0, data.questions.size());
    }

    @IsTest
    static void getPageData_notAnEmergencyGrant_returnsNotEmergencyGrant() {
        Scholarship__c scholarship = scholarshipByName(NAME_STANDARD);
        createApplicant(scholarship, true);

        Test.startTest();
        ScholarshipEmergencyGrantLwcController.PageData data = pageData(scholarship);
        Test.stopTest();

        System.assertEquals(ScholarshipEmergencyGrantLwcController.STATUS_NOT_EMERGENCY_GRANT, data.status);
        System.assertEquals(0, data.questions.size());
    }

    @IsTest
    static void getPageData_criteriaNotConfirmed_requiresCriteria() {
        Scholarship__c scholarship = scholarshipByName(NAME_EMERGENCY);
        createApplicant(scholarship, false);

        Test.startTest();
        ScholarshipEmergencyGrantLwcController.PageData data = pageData(scholarship);
        Test.stopTest();

        System.assertEquals(ScholarshipEmergencyGrantLwcController.STATUS_CRITERIA_REQUIRED, data.status);
        System.assertEquals(null, data.applicantId);
    }

    @IsTest
    static void getPageData_noApplicant_requiresCriteria() {
        Scholarship__c scholarship = scholarshipByName(NAME_EMERGENCY);

        Test.startTest();
        ScholarshipEmergencyGrantLwcController.PageData data = pageData(scholarship);
        Test.stopTest();

        System.assertEquals(ScholarshipEmergencyGrantLwcController.STATUS_CRITERIA_REQUIRED, data.status);
    }

    @IsTest
    static void getPageData_confirmedApplicant_returnsQuestionsExpensesAndDocumentSettings() {
        Scholarship__c scholarship = scholarshipByName(NAME_EMERGENCY);
        Scholarship_Applicant__c applicant = createApplicant(scholarship, true);
        update new Scholarship_Applicant__c(Id = applicant.Id, Question_3_Answer__c = 'Saved answer');

        Test.startTest();
        ScholarshipEmergencyGrantLwcController.PageData data = pageData(scholarship);
        Test.stopTest();

        System.assertEquals(ScholarshipAppLwcService.STATUS_OPEN, data.status);
        System.assertEquals(applicant.Id, data.applicantId);
        System.assertEquals(2, data.questions.size(), 'Only the configured questions are returned');
        System.assertEquals(1, data.questions[0].questionNumber);
        System.assertEquals(3, data.questions[1].questionNumber);
        System.assertEquals('Saved answer', data.questions[1].answer);
        System.assertEquals(new List<String>{'Groceries', 'Utilities', 'Other'}, data.expenseOptions, 'The values chosen on the scholarship, in picklist order');
        System.assertEquals(0, data.selectedExpenses.size());
        System.assertEquals(true, data.allowDocuments);
        System.assertEquals(10, data.maxDocuments);
        System.assertEquals(8, data.allowedFileExtensions.size());
        System.assertEquals('.pdf', data.allowedFileExtensions[0]);
        System.assertEquals(0, data.documents.size());
        System.assertEquals(null, data.completionStatementHtml);
    }

    @IsTest
    static void getPageData_noExpensesChosenOnScholarship_offersEveryPicklistValue() {
        Scholarship__c scholarship = scholarshipByName(NAME_EMERGENCY_ALL_EXPENSES);
        createApplicant(scholarship, true);

        Test.startTest();
        ScholarshipEmergencyGrantLwcController.PageData data = pageData(scholarship);
        Test.stopTest();

        System.assertEquals(Scholarship__c.Emergency_Grant_Eligible_Expenses__c.getDescribe().getPicklistValues().size(), data.expenseOptions.size());
        System.assert(data.expenseOptions.contains('Other'));
    }

    @IsTest
    static void getPageData_documentUploadOff_returnsNoDocumentSettings() {
        Scholarship__c scholarship = scholarshipByName(NAME_EMERGENCY_ALL_EXPENSES);
        Scholarship_Applicant__c applicant = createApplicant(scholarship, true);
        createAcceptedDocuments(applicant.Id, 1);

        Test.startTest();
        ScholarshipEmergencyGrantLwcController.PageData data = pageData(scholarship);
        Test.stopTest();

        System.assertEquals(false, data.allowDocuments);
        System.assertEquals(0, data.allowedFileExtensions.size());
        System.assertEquals(0, data.documents.size());
    }

    @IsTest
    static void getPageData_savedExpenses_areSplitIntoValuesAndOtherText() {
        Scholarship__c scholarship = scholarshipByName(NAME_EMERGENCY);
        Scholarship_Applicant__c applicant = createApplicant(scholarship, true);
        update new Scholarship_Applicant__c(Id = applicant.Id, Emergency_Grant_Eligible_Expenses__c = 'Groceries;Other: Car seat');

        Test.startTest();
        ScholarshipEmergencyGrantLwcController.PageData data = pageData(scholarship);
        Test.stopTest();

        System.assertEquals(new List<String>{'Groceries', 'Other'}, data.selectedExpenses);
        System.assertEquals('Car seat', data.otherExpense);
    }

    @IsTest
    static void getPageData_savedDocuments_areListedWithTheirNames() {
        Scholarship__c scholarship = scholarshipByName(NAME_EMERGENCY);
        Scholarship_Applicant__c applicant = createApplicant(scholarship, true);
        Id documentId = createFile(applicant.Id, ScholarshipEmergencyGrantLwcController.DOCUMENT_PREFIX + 'Lease', 'Lease.pdf');
        createFile(applicant.Id, 'Essay1_Other', 'other.pdf');

        Test.startTest();
        ScholarshipEmergencyGrantLwcController.PageData data = pageData(scholarship);
        Test.stopTest();

        System.assertEquals(1, data.documents.size(), 'Only files with the document prefix count');
        System.assertEquals(documentId, data.documents[0].documentId);
        System.assertEquals('Lease.pdf', data.documents[0].filename);
    }

    @IsTest
    static void getPageData_completionStatement_returnsStatementAndInitials() {
        Scholarship__c scholarship = scholarshipByName(NAME_EMERGENCY_STATEMENT);
        Scholarship_Applicant__c applicant = createApplicant(scholarship, true);
        update new Scholarship_Applicant__c(Id = applicant.Id, Signature__c = 'AB');

        Test.startTest();
        ScholarshipEmergencyGrantLwcController.PageData data = pageData(scholarship);
        Test.stopTest();

        System.assertEquals('<p>I agree to the terms.</p>', data.completionStatementHtml);
        System.assertEquals('AB', data.signature);
    }

    // ---- saveAnswers ----

    @IsTest
    static void save_storesAnswersAndExpenses() {
        Scholarship__c scholarship = scholarshipByName(NAME_EMERGENCY);
        Scholarship_Applicant__c applicant = createApplicant(scholarship, true);

        Test.startTest();
        ScholarshipEmergencyGrantLwcController.SaveResult result = save(scholarship, completeAnswers(),
                new List<String>{'Other', 'Utilities', 'Groceries'}, '  Tire; replacement ');
        Test.stopTest();

        System.assertEquals(true, result.success, result.message);
        Scholarship_Applicant__c saved = reload(applicant.Id);
        System.assertEquals('Answer one', saved.Question_1_Answer__c);
        System.assertEquals('Answer three', saved.Question_3_Answer__c);
        System.assertEquals('Groceries;Utilities;Other: Tire, replacement', saved.Emergency_Grant_Eligible_Expenses__c,
                'Picklist order, with the other text on "Other" and no ";" inside it');
    }

    @IsTest
    static void save_otherTextIsDroppedWhenOtherIsNotChecked() {
        Scholarship__c scholarship = scholarshipByName(NAME_EMERGENCY);
        Scholarship_Applicant__c applicant = createApplicant(scholarship, true);

        Test.startTest();
        ScholarshipEmergencyGrantLwcController.SaveResult result = save(scholarship, new Map<String, String>(),
                new List<String>{'Groceries'}, 'Left over text');
        Test.stopTest();

        System.assertEquals(true, result.success, result.message);
        System.assertEquals('Groceries', reload(applicant.Id).Emergency_Grant_Eligible_Expenses__c);
    }

    @IsTest
    static void save_otherCheckedWithoutText_isSavedAsOther() {
        Scholarship__c scholarship = scholarshipByName(NAME_EMERGENCY);
        Scholarship_Applicant__c applicant = createApplicant(scholarship, true);

        Test.startTest();
        ScholarshipEmergencyGrantLwcController.SaveResult result = save(scholarship, new Map<String, String>(),
                new List<String>{'Other'}, '   ');
        Test.stopTest();

        System.assertEquals(true, result.success, result.message);
        System.assertEquals('Other', reload(applicant.Id).Emergency_Grant_Eligible_Expenses__c);
    }

    @IsTest
    static void save_expensesThatAreNotOffered_areIgnoredAndNothingCheckedClearsThem() {
        Scholarship__c scholarship = scholarshipByName(NAME_EMERGENCY);
        Scholarship_Applicant__c applicant = createApplicant(scholarship, true);
        update new Scholarship_Applicant__c(Id = applicant.Id, Emergency_Grant_Eligible_Expenses__c = 'Groceries');

        Test.startTest();
        // "Housing/Rent Payments" is a picklist value, but this scholarship does not offer it.
        ScholarshipEmergencyGrantLwcController.SaveResult result = save(scholarship, new Map<String, String>(),
                new List<String>{'Housing/Rent Payments', 'Not a value'}, null);
        Test.stopTest();

        System.assertEquals(true, result.success, result.message);
        System.assertEquals(null, reload(applicant.Id).Emergency_Grant_Eligible_Expenses__c);
    }

    @IsTest
    static void save_nullExpenses_leavesSavedExpensesAlone() {
        Scholarship__c scholarship = scholarshipByName(NAME_EMERGENCY);
        Scholarship_Applicant__c applicant = createApplicant(scholarship, true);
        update new Scholarship_Applicant__c(Id = applicant.Id, Emergency_Grant_Eligible_Expenses__c = 'Groceries');

        Test.startTest();
        ScholarshipEmergencyGrantLwcController.SaveResult result = save(scholarship, completeAnswers(), null, null);
        Test.stopTest();

        System.assertEquals(true, result.success, result.message);
        System.assertEquals('Groceries', reload(applicant.Id).Emergency_Grant_Eligible_Expenses__c);
    }

    @IsTest
    static void save_otherTextTooLong_isRejected() {
        Scholarship__c scholarship = scholarshipByName(NAME_EMERGENCY);
        Scholarship_Applicant__c applicant = createApplicant(scholarship, true);

        Test.startTest();
        ScholarshipEmergencyGrantLwcController.SaveResult result = save(scholarship, new Map<String, String>(),
                new List<String>{'Other'}, 'x'.repeat(ScholarshipEmergencyGrantLwcController.MAX_OTHER_EXPENSE_LENGTH + 1));
        Test.stopTest();

        System.assertEquals(false, result.success);
        System.assert(result.message.contains('too long'), result.message);
        System.assertEquals(null, reload(applicant.Id).Emergency_Grant_Eligible_Expenses__c);
    }

    @IsTest
    static void save_answerTooLong_isRejected() {
        Scholarship__c scholarship = scholarshipByName(NAME_EMERGENCY);
        Scholarship_Applicant__c applicant = createApplicant(scholarship, true);

        Test.startTest();
        ScholarshipEmergencyGrantLwcController.SaveResult result = save(scholarship,
                new Map<String, String>{'1' => 'x'.repeat(ScholarshipEmergencyGrantLwcController.MAX_ANSWER_LENGTH + 1)}, null, null);
        Test.stopTest();

        System.assertEquals(false, result.success);
        System.assert(result.message.contains('question 1'), result.message);
        System.assertEquals(null, reload(applicant.Id).Question_1_Answer__c);
    }

    @IsTest
    static void save_answersForQuestionsTheScholarshipDoesNotAsk_areRejected() {
        Scholarship__c scholarship = scholarshipByName(NAME_EMERGENCY);
        Scholarship_Applicant__c applicant = createApplicant(scholarship, true);

        Test.startTest();
        // Question 2 is not configured on this scholarship.
        ScholarshipEmergencyGrantLwcController.SaveResult result = save(scholarship, new Map<String, String>{'2' => 'Sneaky'}, null, null);
        Test.stopTest();

        System.assertEquals(false, result.success);
        System.assertEquals(null, reload(applicant.Id).Question_2_Answer__c);
    }

    @IsTest
    static void save_notAnEmergencyGrant_isRefused() {
        Scholarship__c scholarship = scholarshipByName(NAME_STANDARD);
        Scholarship_Applicant__c applicant = createApplicant(scholarship, true);

        Test.startTest();
        ScholarshipEmergencyGrantLwcController.SaveResult result = save(scholarship, new Map<String, String>{'1' => 'Answer'}, null, null);
        Test.stopTest();

        System.assertEquals(false, result.success);
        System.assertEquals(ScholarshipEmergencyGrantLwcController.STATUS_NOT_EMERGENCY_GRANT, result.status);
        System.assertEquals(null, reload(applicant.Id).Question_1_Answer__c);
    }

    @IsTest
    static void save_closedScholarship_isRefused() {
        Scholarship__c scholarship = scholarshipByName(NAME_EMERGENCY_CLOSED);
        Scholarship_Applicant__c applicant = createApplicant(scholarship, true);

        Test.startTest();
        ScholarshipEmergencyGrantLwcController.SaveResult result = save(scholarship, new Map<String, String>{'1' => 'Answer'}, null, null);
        Test.stopTest();

        System.assertEquals(false, result.success);
        System.assertEquals(ScholarshipAppLwcService.STATUS_CLOSED, result.status);
        System.assertEquals(null, reload(applicant.Id).Question_1_Answer__c);
    }

    @IsTest
    static void save_criteriaNotConfirmed_isRefused() {
        Scholarship__c scholarship = scholarshipByName(NAME_EMERGENCY);
        Scholarship_Applicant__c applicant = createApplicant(scholarship, false);

        Test.startTest();
        ScholarshipEmergencyGrantLwcController.SaveResult result = save(scholarship, new Map<String, String>{'1' => 'Answer'}, null, null);
        Test.stopTest();

        System.assertEquals(false, result.success);
        System.assertEquals(ScholarshipEmergencyGrantLwcController.STATUS_CRITERIA_REQUIRED, result.status);
        System.assertEquals(null, reload(applicant.Id).Question_1_Answer__c);
    }

    @IsTest
    static void save_unknownScholarship_returnsNotFound() {
        Test.startTest();
        ScholarshipEmergencyGrantLwcController.SaveResult result = ScholarshipEmergencyGrantLwcController.saveAnswersForContact(
                'does-not-exist', new Map<String, String>(), null, null, null, null, student().Id, ScholarshipAppLwcService.evaluateAccess('does-not-exist', student().Id));
        Test.stopTest();

        System.assertEquals(false, result.success);
        System.assertEquals(ScholarshipAppLwcService.STATUS_NOT_FOUND, result.status);
    }

    @IsTest
    static void save_initials_areSavedOnlyWhenThereIsACompletionStatement() {
        Scholarship__c withStatement = scholarshipByName(NAME_EMERGENCY_STATEMENT);
        Scholarship_Applicant__c applicant = createApplicant(withStatement, true);
        Scholarship__c withoutStatement = scholarshipByName(NAME_EMERGENCY_ALL_EXPENSES);
        Scholarship_Applicant__c otherApplicant = createApplicant(withoutStatement, true);

        Test.startTest();
        ScholarshipEmergencyGrantLwcController.SaveResult saved = save(withStatement, new Map<String, String>(), null, null, ' AB ');
        ScholarshipEmergencyGrantLwcController.SaveResult ignored = save(withoutStatement, new Map<String, String>(), null, null, 'CD');
        ScholarshipEmergencyGrantLwcController.SaveResult tooLong = save(withStatement, new Map<String, String>(), null, null,
                'x'.repeat(ScholarshipEmergencyGrantLwcController.MAX_SIGNATURE_LENGTH + 1));
        Test.stopTest();

        System.assertEquals(true, saved.success, saved.message);
        System.assertEquals(true, ignored.success, ignored.message);
        System.assertEquals(false, tooLong.success);
        System.assertEquals('AB', reload(applicant.Id).Signature__c);
        System.assertEquals(null, reload(otherApplicant.Id).Signature__c);
    }

    // ---- submitApplication ----

    @IsTest
    static void submit_incomplete_keepsAnswersAndNamesTheMissingFields() {
        Scholarship__c scholarship = scholarshipByName(NAME_EMERGENCY);
        Scholarship_Applicant__c applicant = createApplicant(scholarship, true);

        Test.startTest();
        ScholarshipEmergencyGrantLwcController.SaveResult result = submit(scholarship,
                new Map<String, String>{'1' => 'Answer one'}, new List<String>(), null, null);
        Test.stopTest();

        System.assertEquals(false, result.success);
        System.assertEquals(new List<String>{'question:3', 'expenses'}, result.invalidFields);
        Scholarship_Applicant__c saved = reload(applicant.Id);
        System.assertEquals('Answer one', saved.Question_1_Answer__c, 'What was entered stays saved');
        System.assertEquals(false, saved.Scholarship_Complete__c);
    }

    @IsTest
    static void submit_otherWithoutText_isIncomplete() {
        Scholarship__c scholarship = scholarshipByName(NAME_EMERGENCY);
        createApplicant(scholarship, true);

        Test.startTest();
        ScholarshipEmergencyGrantLwcController.SaveResult result = submit(scholarship, completeAnswers(),
                new List<String>{'Groceries', 'Other'}, '  ', null);
        Test.stopTest();

        System.assertEquals(false, result.success);
        System.assertEquals(new List<String>{'expensesOther'}, result.invalidFields);
    }

    @IsTest
    static void submit_missingInitials_isIncompleteWhenThereIsACompletionStatement() {
        Scholarship__c scholarship = scholarshipByName(NAME_EMERGENCY_STATEMENT);
        createApplicant(scholarship, true);

        Test.startTest();
        ScholarshipEmergencyGrantLwcController.SaveResult result = submit(scholarship,
                new Map<String, String>{'1' => 'Answer one'}, new List<String>{'Groceries'}, null, null);
        Test.stopTest();

        System.assertEquals(false, result.success);
        System.assertEquals(new List<String>{'signature'}, result.invalidFields);
    }

    @IsTest
    static void submit_complete_marksTheApplicationSubmitted() {
        Scholarship__c scholarship = scholarshipByName(NAME_EMERGENCY);
        Scholarship_Applicant__c applicant = createApplicant(scholarship, true);

        Test.startTest();
        ScholarshipEmergencyGrantLwcController.SaveResult result = submit(scholarship, completeAnswers(),
                new List<String>{'Groceries', 'Other'}, 'Car seat', null);
        Test.stopTest();

        System.assertEquals(true, result.success, result.message);
        System.assertEquals(true, result.submitEmailFailed, 'No email template or sender is set on the scholarship');
        Scholarship_Applicant__c saved = reload(applicant.Id);
        System.assertEquals(true, saved.Scholarship_Complete__c);
        System.assertEquals(ScholarshipEmergencyGrantLwcController.APPLICANT_STATUS_SUBMITTED, saved.Scholarship_Status__c);
        System.assertNotEquals(null, saved.Scholarship_Date_Submitted__c);
        System.assertEquals('Groceries;Other: Car seat', saved.Emergency_Grant_Eligible_Expenses__c);
    }

    @IsTest
    static void submit_completeWithoutDocuments_isAllowed() {
        Scholarship__c scholarship = scholarshipByName(NAME_EMERGENCY);
        createApplicant(scholarship, true);

        Test.startTest();
        ScholarshipEmergencyGrantLwcController.SaveResult result = submit(scholarship, completeAnswers(), new List<String>{'Utilities'}, null, null);
        Test.stopTest();

        System.assertEquals(true, result.success, result.message);
    }

    @IsTest
    static void submit_afterSubmitting_isRefused() {
        Scholarship__c scholarship = scholarshipByName(NAME_EMERGENCY);
        createApplicant(scholarship, true);
        submit(scholarship, completeAnswers(), new List<String>{'Utilities'}, null, null);

        Test.startTest();
        ScholarshipEmergencyGrantLwcController.SaveResult result = submit(scholarship, completeAnswers(), new List<String>{'Utilities'}, null, null);
        Test.stopTest();

        System.assertEquals(false, result.success);
        System.assertEquals(ScholarshipAppLwcService.STATUS_COMPLETE, result.status);
    }

    // ---- attachDocuments ----

    @IsTest
    static void attach_acceptsAnUploadedFileAndRenamesIt() {
        Scholarship__c scholarship = scholarshipByName(NAME_EMERGENCY);
        Scholarship_Applicant__c applicant = createApplicant(scholarship, true);
        Id documentId = createFile(applicant.Id, 'Lease', 'Lease.pdf');

        Test.startTest();
        ScholarshipEmergencyGrantLwcController.SaveResult result = attach(scholarship, new List<Id>{documentId});
        Test.stopTest();

        System.assertEquals(true, result.success, result.message);
        System.assertEquals(1, result.documents.size());
        System.assertEquals(documentId, result.documents[0].documentId);
        System.assertEquals('Lease.pdf', result.documents[0].filename);
        System.assertEquals(ScholarshipEmergencyGrantLwcController.DOCUMENT_PREFIX + 'Lease', documentTitle(documentId));
    }

    @IsTest
    static void attach_severalFilesAtOnce_areAllAccepted() {
        Scholarship__c scholarship = scholarshipByName(NAME_EMERGENCY);
        Scholarship_Applicant__c applicant = createApplicant(scholarship, true);
        Id first = createFile(applicant.Id, 'Bill', 'Bill.png');
        Id second = createFile(applicant.Id, 'Receipt', 'Receipt.JPG');

        Test.startTest();
        ScholarshipEmergencyGrantLwcController.SaveResult result = attach(scholarship, new List<Id>{first, second});
        Test.stopTest();

        System.assertEquals(true, result.success, result.message);
        System.assertEquals(2, result.documents.size());
    }

    @IsTest
    static void attach_sameFileConfirmedTwice_isNotRenamedAgain() {
        Scholarship__c scholarship = scholarshipByName(NAME_EMERGENCY);
        Scholarship_Applicant__c applicant = createApplicant(scholarship, true);
        Id documentId = createFile(applicant.Id, 'Lease', 'Lease.pdf');
        attach(scholarship, new List<Id>{documentId});

        Test.startTest();
        ScholarshipEmergencyGrantLwcController.SaveResult result = attach(scholarship, new List<Id>{documentId, documentId});
        Test.stopTest();

        System.assertEquals(true, result.success, result.message);
        System.assertEquals(1, result.documents.size());
        System.assertEquals(ScholarshipEmergencyGrantLwcController.DOCUMENT_PREFIX + 'Lease', documentTitle(documentId));
    }

    @IsTest
    static void attach_fileTypeThatIsNotAllowed_isRejectedAndRemoved() {
        Scholarship__c scholarship = scholarshipByName(NAME_EMERGENCY);
        Scholarship_Applicant__c applicant = createApplicant(scholarship, true);
        Id documentId = createFile(applicant.Id, 'Program', 'Program.exe');

        Test.startTest();
        ScholarshipEmergencyGrantLwcController.SaveResult result = attach(scholarship, new List<Id>{documentId});
        Test.stopTest();

        System.assertEquals(false, result.success);
        System.assert(result.message.contains('Program.exe'), result.message);
        System.assert(result.message.contains('.pdf'), result.message);
        System.assertEquals(false, documentExists(documentId));
        System.assertEquals(0, result.documents.size());
    }

    @IsTest
    static void attach_overTheLimit_rejectsTheExtraFilesAndKeepsTheRest() {
        Scholarship__c scholarship = scholarshipByName(NAME_EMERGENCY);
        Scholarship_Applicant__c applicant = createApplicant(scholarship, true);
        createAcceptedDocuments(applicant.Id, ScholarshipEmergencyGrantLwcController.MAX_DOCUMENTS - 1);
        Id fits = createFile(applicant.Id, 'Fits', 'Fits.pdf');
        Id extraOne = createFile(applicant.Id, 'Extra one', 'Extra1.pdf');
        Id extraTwo = createFile(applicant.Id, 'Extra two', 'Extra2.pdf');

        Test.startTest();
        ScholarshipEmergencyGrantLwcController.SaveResult result = attach(scholarship, new List<Id>{fits, extraOne, extraTwo});
        Test.stopTest();

        System.assertEquals(false, result.success);
        System.assertEquals(1, result.message.countMatches('up to 10 documents'), 'The limit is reported once');
        System.assertEquals(ScholarshipEmergencyGrantLwcController.MAX_DOCUMENTS, result.documents.size());
        System.assertEquals(true, documentExists(fits));
        System.assertEquals(false, documentExists(extraOne));
        System.assertEquals(false, documentExists(extraTwo));
    }

    @IsTest
    static void attach_whenTheApplicationIsFull_rejectsTheFile() {
        Scholarship__c scholarship = scholarshipByName(NAME_EMERGENCY);
        Scholarship_Applicant__c applicant = createApplicant(scholarship, true);
        createAcceptedDocuments(applicant.Id, ScholarshipEmergencyGrantLwcController.MAX_DOCUMENTS);
        Id documentId = createFile(applicant.Id, 'One too many', 'Many.pdf');

        Test.startTest();
        ScholarshipEmergencyGrantLwcController.SaveResult result = attach(scholarship, new List<Id>{documentId});
        Test.stopTest();

        System.assertEquals(false, result.success);
        System.assertEquals(false, documentExists(documentId));
        System.assertEquals(ScholarshipEmergencyGrantLwcController.MAX_DOCUMENTS, result.documents.size());
    }

    @IsTest
    static void attach_whenTheScholarshipDoesNotAllowDocuments_rejectsAndRemovesTheFile() {
        Scholarship__c scholarship = scholarshipByName(NAME_EMERGENCY_ALL_EXPENSES);
        Scholarship_Applicant__c applicant = createApplicant(scholarship, true);
        Id documentId = createFile(applicant.Id, 'Lease', 'Lease.pdf');

        Test.startTest();
        ScholarshipEmergencyGrantLwcController.SaveResult result = attach(scholarship, new List<Id>{documentId});
        Test.stopTest();

        System.assertEquals(false, result.success);
        System.assert(result.message.contains('not available'), result.message);
        System.assertEquals(false, documentExists(documentId));
    }

    @IsTest
    static void attach_fileLinkedToAnotherRecord_isNotFoundAndLeftAlone() {
        Scholarship__c scholarship = scholarshipByName(NAME_EMERGENCY);
        createApplicant(scholarship, true);
        Account account = [SELECT Id FROM Account LIMIT 1];
        Id documentId = createFile(account.Id, 'Elsewhere', 'Elsewhere.pdf');

        Test.startTest();
        ScholarshipEmergencyGrantLwcController.SaveResult result = attach(scholarship, new List<Id>{documentId});
        Test.stopTest();

        System.assertEquals(false, result.success);
        System.assertEquals(ScholarshipEmergencyGrantLwcController.MSG_FILE_NOT_FOUND, result.message);
        System.assertEquals(true, documentExists(documentId), 'A file that is not on the application is not touched');
        System.assertEquals('Elsewhere', documentTitle(documentId));
    }

    @IsTest
    static void attach_noUsableIds_isNotFound() {
        Scholarship__c scholarship = scholarshipByName(NAME_EMERGENCY);
        createApplicant(scholarship, true);

        Test.startTest();
        ScholarshipEmergencyGrantLwcController.SaveResult nothing = ScholarshipEmergencyGrantLwcController.attachDocumentsForContact(
                scholarship.Scholarship_ID__c, null, student().Id, accessFor(scholarship));
        ScholarshipEmergencyGrantLwcController.SaveResult garbage = ScholarshipEmergencyGrantLwcController.attachDocumentsForContact(
                scholarship.Scholarship_ID__c, new List<String>{'not an id', ''}, student().Id, accessFor(scholarship));
        Test.stopTest();

        System.assertEquals(false, nothing.success);
        System.assertEquals(ScholarshipEmergencyGrantLwcController.MSG_FILE_NOT_FOUND, nothing.message);
        System.assertEquals(false, garbage.success);
        System.assertEquals(ScholarshipEmergencyGrantLwcController.MSG_FILE_NOT_FOUND, garbage.message);
    }

    @IsTest
    static void attach_notAnEmergencyGrant_isRefused() {
        Scholarship__c scholarship = scholarshipByName(NAME_STANDARD);
        Scholarship_Applicant__c applicant = createApplicant(scholarship, true);
        Id documentId = createFile(applicant.Id, 'Lease', 'Lease.pdf');

        Test.startTest();
        ScholarshipEmergencyGrantLwcController.SaveResult result = attach(scholarship, new List<Id>{documentId});
        Test.stopTest();

        System.assertEquals(false, result.success);
        System.assertEquals(ScholarshipEmergencyGrantLwcController.STATUS_NOT_EMERGENCY_GRANT, result.status);
        System.assertEquals('Lease', documentTitle(documentId));
    }

    // ---- deleteDocument ----

    @IsTest
    static void delete_removesTheDocument() {
        Scholarship__c scholarship = scholarshipByName(NAME_EMERGENCY);
        Scholarship_Applicant__c applicant = createApplicant(scholarship, true);
        Id documentId = createFile(applicant.Id, ScholarshipEmergencyGrantLwcController.DOCUMENT_PREFIX + 'Lease', 'Lease.pdf');
        Id keptId = createFile(applicant.Id, ScholarshipEmergencyGrantLwcController.DOCUMENT_PREFIX + 'Bill', 'Bill.pdf');

        Test.startTest();
        ScholarshipEmergencyGrantLwcController.SaveResult result = deleteDocument(scholarship, documentId);
        Test.stopTest();

        System.assertEquals(true, result.success, result.message);
        System.assertEquals(false, documentExists(documentId));
        System.assertEquals(true, documentExists(keptId));
        System.assertEquals(1, result.documents.size());
        System.assertEquals(keptId, result.documents[0].documentId);
    }

    @IsTest
    static void delete_aFileThatIsNotADocumentOfTheApplication_isNotFoundAndLeftAlone() {
        Scholarship__c scholarship = scholarshipByName(NAME_EMERGENCY);
        Scholarship_Applicant__c applicant = createApplicant(scholarship, true);
        Id essayFile = createFile(applicant.Id, 'Essay1_Lease', 'Lease.pdf');

        Test.startTest();
        ScholarshipEmergencyGrantLwcController.SaveResult result = deleteDocument(scholarship, essayFile);
        ScholarshipEmergencyGrantLwcController.SaveResult unknown = deleteDocument(scholarship, null);
        Test.stopTest();

        System.assertEquals(false, result.success);
        System.assertEquals(ScholarshipEmergencyGrantLwcController.MSG_FILE_NOT_FOUND, result.message);
        System.assertEquals(true, documentExists(essayFile));
        System.assertEquals(false, unknown.success);
    }

    @IsTest
    static void delete_afterSubmitting_isRefused() {
        Scholarship__c scholarship = scholarshipByName(NAME_EMERGENCY);
        Scholarship_Applicant__c applicant = createApplicant(scholarship, true);
        Id documentId = createFile(applicant.Id, ScholarshipEmergencyGrantLwcController.DOCUMENT_PREFIX + 'Lease', 'Lease.pdf');
        submit(scholarship, completeAnswers(), new List<String>{'Utilities'}, null, null);

        Test.startTest();
        ScholarshipEmergencyGrantLwcController.SaveResult result = deleteDocument(scholarship, documentId);
        Test.stopTest();

        System.assertEquals(false, result.success);
        System.assertEquals(ScholarshipAppLwcService.STATUS_COMPLETE, result.status);
        System.assertEquals(true, documentExists(documentId));
    }

    // ---- expense helpers ----

    @IsTest
    static void parseExpenses_dropsValuesThatAreNoLongerOffered() {
        List<String> options = new List<String>{'Groceries', 'Utilities', 'Other'};

        Test.startTest();
        ScholarshipEmergencyGrantLwcController.ExpenseSelection both = ScholarshipEmergencyGrantLwcController.parseExpenses(
                'Groceries;Gasoline Costs;Other: Car seat; ;Groceries', options);
        ScholarshipEmergencyGrantLwcController.ExpenseSelection noOther = ScholarshipEmergencyGrantLwcController.parseExpenses(
                'Other: Car seat', new List<String>{'Groceries'});
        ScholarshipEmergencyGrantLwcController.ExpenseSelection empty = ScholarshipEmergencyGrantLwcController.parseExpenses(null, options);
        Test.stopTest();

        System.assertEquals(new List<String>{'Groceries', 'Other'}, both.selected);
        System.assertEquals('Car seat', both.other);
        System.assertEquals(0, noOther.selected.size(), '"Other" is dropped when it is not offered');
        System.assertEquals(null, noOther.other);
        System.assertEquals(0, empty.selected.size());
    }

    @IsTest
    static void buildExpenses_keepsPicklistOrderAndOnlyTheOtherTextOnOther() {
        List<String> options = new List<String>{'Groceries', 'Utilities', 'Other'};

        Test.startTest();
        String text = ScholarshipEmergencyGrantLwcController.buildExpenses(new List<String>{'Other', 'Groceries', 'Groceries'}, 'Car seat', options);
        String none = ScholarshipEmergencyGrantLwcController.buildExpenses(new List<String>(), 'Car seat', options);
        Test.stopTest();

        System.assertEquals('Groceries;Other: Car seat', text);
        System.assertEquals(null, none);
    }

    // ---- meeting dates ----

    @IsTest
    static void save_meetingDates_storesCentralTimeAndReloadsThem() {
        Scholarship__c scholarship = scholarshipByName(NAME_EMERGENCY);
        Scholarship_Applicant__c applicant = createApplicant(scholarship, true);

        Test.startTest();
        ScholarshipEmergencyGrantLwcController.SaveResult result = saveMeetingDates(scholarship,
                new List<String>{'2026-12-15T16:00:00.000Z', '', '2027-07-01T15:30:00.000Z'});
        ScholarshipEmergencyGrantLwcController.PageData data = pageData(scholarship);
        Test.stopTest();

        System.assertEquals(true, result.success, result.message);
        System.assertEquals('12/15/2026 10:00 AM CST\n07/01/2027 10:30 AM CDT', reload(applicant.Id).Emergency_Grant_Meeting_Dates__c);
        System.assertEquals(new List<String>{'2026-12-15T16:00:00.000Z', '2027-07-01T15:30:00.000Z'}, data.meetingDates);
    }

    @IsTest
    static void save_invalidMeetingDate_isRefused() {
        Scholarship__c scholarship = scholarshipByName(NAME_EMERGENCY);
        Scholarship_Applicant__c applicant = createApplicant(scholarship, true);

        Test.startTest();
        ScholarshipEmergencyGrantLwcController.SaveResult result = saveMeetingDates(scholarship, new List<String>{'not a date'});
        Test.stopTest();

        System.assertEquals(false, result.success);
        System.assert(result.message.contains('Meeting date 1'), result.message);
        System.assertEquals(null, reload(applicant.Id).Emergency_Grant_Meeting_Dates__c);
    }

    @IsTest
    static void save_withoutMeetingDates_keepsTheSavedOnes() {
        Scholarship__c scholarship = scholarshipByName(NAME_EMERGENCY);
        Scholarship_Applicant__c applicant = createApplicant(scholarship, true);
        saveMeetingDates(scholarship, new List<String>{'2026-12-15T16:00:00.000Z'});

        Test.startTest();
        save(scholarship, completeAnswers(), null, null);
        Test.stopTest();

        System.assertEquals('12/15/2026 10:00 AM CST', reload(applicant.Id).Emergency_Grant_Meeting_Dates__c);
    }

    @IsTest
    static void formatMeetingDate_writesMidnightAndNoonAs12() {
        Test.startTest();
        String midnight = ScholarshipEmergencyGrantLwcController.formatMeetingDate(Datetime.newInstanceGmt(2026, 12, 16, 6, 0, 0));
        String noon = ScholarshipEmergencyGrantLwcController.formatMeetingDate(Datetime.newInstanceGmt(2026, 12, 15, 18, 5, 0));
        Test.stopTest();

        System.assertEquals('12/16/2026 12:00 AM CST', midnight);
        System.assertEquals('12/15/2026 12:05 PM CST', noon);
    }

    @IsTest
    static void parseMeetingDate_readsBackWhatWasWrittenAndRejectsAnythingElse() {
        Datetime summer = Datetime.newInstanceGmt(2027, 7, 1, 15, 30, 0);

        Test.startTest();
        Datetime roundTrip = ScholarshipEmergencyGrantLwcController.parseMeetingDate(
                ScholarshipEmergencyGrantLwcController.formatMeetingDate(summer));
        Datetime garbage = ScholarshipEmergencyGrantLwcController.parseMeetingDate('next Tuesday');
        Datetime badMonth = ScholarshipEmergencyGrantLwcController.parseMeetingDate('13/01/2026 10:00 AM CST');
        Datetime badHour = ScholarshipEmergencyGrantLwcController.parseMeetingDate('12/15/2026 13:00 PM CST');
        Test.stopTest();

        System.assertEquals(summer, roundTrip);
        System.assertEquals(null, garbage);
        System.assertEquals(null, badMonth);
        System.assertEquals(null, badHour);
    }

    // ---- several applications per scholarship ----

    @IsTest
    static void getPageData_afterSubmitting_sendsTheStudentToPage1ForANewApplication() {
        Scholarship__c scholarship = scholarshipByName(NAME_EMERGENCY);
        createApplicant(scholarship, true);
        submit(scholarship, completeAnswers(), new List<String>{'Groceries'}, null, null);

        Test.startTest();
        ScholarshipEmergencyGrantLwcController.PageData data = pageData(scholarship);
        Test.stopTest();

        System.assertEquals(ScholarshipEmergencyGrantLwcController.STATUS_CRITERIA_REQUIRED, data.status);
    }

    @IsTest
    static void getPageData_withASubmittedAndAnInProgressApplication_showsTheInProgressOne() {
        Scholarship__c scholarship = scholarshipByName(NAME_EMERGENCY);
        insert new Scholarship_Applicant__c(Scholarship__c = scholarship.Id, Contact__c = student().Id, Confirmed_Criteria__c = true,
                Scholarship_Complete__c = true, Question_1_Answer__c = 'Old answer', Scholarship_Date_Started__c = Datetime.now().addDays(-2));
        Scholarship_Applicant__c inProgress = new Scholarship_Applicant__c(Scholarship__c = scholarship.Id, Contact__c = student().Id,
                Confirmed_Criteria__c = true, Question_1_Answer__c = 'New answer', Scholarship_Date_Started__c = Datetime.now().addDays(-1));
        insert inProgress;

        Test.startTest();
        ScholarshipEmergencyGrantLwcController.PageData data = pageData(scholarship);
        Test.stopTest();

        System.assertEquals(ScholarshipAppLwcService.STATUS_OPEN, data.status);
        System.assertEquals(inProgress.Id, data.applicantId);
        System.assertEquals('New answer', data.questions[0].answer);
    }
}
