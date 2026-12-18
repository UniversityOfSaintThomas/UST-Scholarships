/**
 * Apex controller for the scholarshipEmergencyGrantLwc component, the page Emergency Grant applicants use
 * instead of Page 2 of the scholarship application.
 *
 * It covers the application questions (Question_1..8), the eligible expenses the applicant checks (with a
 * free text value for "Other"), when the scholarship allows it up to 10 supporting documents, and up to three
 * dates and times the applicant is available for a follow-up meeting. Save & Submit validates the whole
 * application, marks it complete and sends the confirmation email.
 *
 * Page 1 has already created the applicant and recorded the criteria confirmation, so every method here passes
 * the same gates as Page 2: the scholarship is open, the running user's applicant exists with the criteria
 * confirmed, and the scholarship's record type is Emergency Grant. The scholarship id (the "sid" URL parameter)
 * is passed in explicitly and the applicant's Contact is always derived on the server from the running user.
 *
 * A student can submit any number of Emergency Grant applications while the scholarship is open. The applicant
 * used here is always the most recently started one that is not submitted (see
 * ScholarshipAppLwcService.getApplicantForContact); once every application is submitted, Page 1 starts a new one.
 *
 * Only the answer, expenses, meeting dates, initials and completion fields are written, so nothing else on the
 * applicant record can be overwritten.
 *
 * Meeting dates are always shown and stored in Central Time (America/Chicago), one per line, for example
 * "12/15/2026 10:00 AM CST" (or "CDT" during daylight saving time). The abbreviation makes each line an exact
 * moment, so it can be parsed back to fill in the date and time pickers when the applicant returns.
 *
 * Documents are Salesforce Files (ContentVersion/ContentDocumentLink) uploaded by lightning-file-upload straight
 * onto the applicant record. The server renames each accepted file's title to start with "EmergencyGrantDoc_"
 * so the application's documents can be told apart from any other file on the record, and counts them against
 * the limit of 10.
 */
public with sharing class ScholarshipEmergencyGrantLwcController {

    /**
     * Returned in place of OPEN when the applicant has not confirmed the criteria on Page 1 yet, so the
     * LWC sends them back there instead of letting them skip it.
     */
    public static final String STATUS_CRITERIA_REQUIRED = 'CRITERIA_REQUIRED';

    /** Returned in place of OPEN for a scholarship that is not an Emergency Grant, which uses Page 2 instead. */
    public static final String STATUS_NOT_EMERGENCY_GRANT = 'NOT_EMERGENCY_GRANT';

    // Question_N_Answer__c are long text areas; the same limit as Page 2.
    @TestVisible private static final Integer MAX_ANSWER_LENGTH = 7000;
    private static final Integer QUESTION_COUNT = 8;
    // The text typed next to the "Other" expense.
    @TestVisible private static final Integer MAX_OTHER_EXPENSE_LENGTH = 255;
    // Signature__c (the initials) is a 30 character text field.
    @TestVisible private static final Integer MAX_SIGNATURE_LENGTH = 30;
    @TestVisible private static final Integer MAX_DOCUMENTS = 10;
    // The Scholarship_Status__c value the VF page set when an application was submitted.
    @TestVisible private static final String APPLICANT_STATUS_SUBMITTED = 'Submitted App';

    // The picklist value that asks for free text.
    @TestVisible private static final String OTHER_EXPENSE = 'Other';
    @TestVisible private static final String DOCUMENT_PREFIX = 'EmergencyGrantDoc_';
    // "\_" is a literal underscore in LIKE.
    private static final String DOCUMENT_TITLE_PATTERN = 'EmergencyGrantDoc\\_%';

    // The number of date and time pickers for the follow-up meeting.
    @TestVisible private static final Integer MEETING_DATE_COUNT = 3;
    private static final String CENTRAL_TIME_ZONE = 'America/Chicago';
    // One saved meeting date, as written by formatMeetingDate: "12/15/2026 10:00 AM CST".
    private static final Pattern MEETING_DATE_PATTERN = Pattern.compile('^(\\d{2})/(\\d{2})/(\\d{4}) (\\d{1,2}):(\\d{2}) (AM|PM) (CST|CDT)$');

    @TestVisible private static final List<String> ALLOWED_FILE_EXTENSIONS = new List<String>{
            'pdf', 'doc', 'docx', 'txt', 'rtf', 'jpg', 'jpeg', 'png'
    };

    @TestVisible private static final String MSG_CRITERIA_REQUIRED = 'Please confirm the eligibility criteria before continuing.';
    @TestVisible private static final String MSG_FILE_NOT_FOUND = 'The uploaded file could not be found on your application. Please try uploading it again.';

    public class Question {
        @AuraEnabled public Integer questionNumber;
        @AuraEnabled public String promptHtml;
        @AuraEnabled public String answer;
        @AuraEnabled public Integer maxLength = MAX_ANSWER_LENGTH;
    }

    public class DocumentInfo {
        @AuraEnabled public Id documentId;
        // The name the applicant gave the file, without the "EmergencyGrantDoc_" prefix.
        @AuraEnabled public String filename;
    }

    public class PageData {
        @AuraEnabled public String status;
        @AuraEnabled public String scholarshipName;
        // The record lightning-file-upload attaches documents to.
        @AuraEnabled public Id applicantId;
        @AuraEnabled public List<Question> questions = new List<Question>();
        // The expenses the applicant can check, and which of them are saved.
        @AuraEnabled public List<String> expenseOptions = new List<String>();
        @AuraEnabled public List<String> selectedExpenses = new List<String>();
        // The text saved next to "Other", or null.
        @AuraEnabled public String otherExpense;
        @AuraEnabled public Boolean allowDocuments = false;
        @AuraEnabled public Integer maxDocuments = MAX_DOCUMENTS;
        // With a leading dot (".pdf") so they can be used directly as the file upload "accept" list.
        @AuraEnabled public List<String> allowedFileExtensions = new List<String>();
        @AuraEnabled public List<DocumentInfo> documents = new List<DocumentInfo>();
        // The scholarship's completion statement (HTML), or null when it has none. Initials are only asked for when it is set.
        @AuraEnabled public String completionStatementHtml;
        // The initials the applicant already saved.
        @AuraEnabled public String signature;
        // The saved meeting dates as ISO 8601 UTC strings, the format lightning-input type="datetime" uses.
        @AuraEnabled public List<String> meetingDates = new List<String>();
    }

    public class SaveResult {
        @AuraEnabled public Boolean success = false;
        @AuraEnabled public String status;
        @AuraEnabled public String message;
        // Only set by submitApplication when the application is incomplete: the fields to highlight, such as
        // "question:1", "expenses", "expensesOther" and "signature".
        @AuraEnabled public List<String> invalidFields = new List<String>();
        // Only set by submitApplication: true if the application was submitted but the confirmation email was not sent.
        @AuraEnabled public Boolean submitEmailFailed = false;
        // Only set by attachDocuments and deleteDocument: the application's documents after the call.
        @AuraEnabled public List<DocumentInfo> documents = new List<DocumentInfo>();
    }

    /** The scholarship and the running user's confirmed applicant, once a request has passed the gates. */
    private class RequestContext {
        public Scholarship__c scholarship;
        public Scholarship_Applicant__c applicant;
    }

    /** The expenses saved on an applicant, split back into the checked values and the "Other" text. */
    @TestVisible
    private class ExpenseSelection {
        public List<String> selected = new List<String>();
        public String other;
    }

    /** The result of checking whether an application is complete enough to submit. */
    @TestVisible
    private class SubmitCheck {
        public List<String> messages = new List<String>();
        public List<String> invalidFields = new List<String>();
    }

    /**
     * Everything the Emergency Grant page needs to render, plus the access status. The LWC redirects when the
     * status is anything other than OPEN. Not cacheable: depends on the current time and the applicant's record.
     *
     * @param sid The scholarship id from the "sid" URL parameter.
     * @return The questions, expense options, saved values, documents and the access status.
     */
    @AuraEnabled(cacheable=false)
    public static PageData getPageData(String sid) {
        return buildPageData(sid, ScholarshipAppLwcService.getActiveContactId(), ScholarshipAppLwcService.getAccessStatus(sid));
    }

    /**
     * Saves what the applicant entered so far without requiring any answer (Save & Finish Later). Documents are
     * not part of this call: they are stored by lightning-file-upload and confirmed with attachDocuments.
     *
     * @param sid The scholarship id from the "sid" URL parameter.
     * @param answers Question number ("1".."8") mapped to the answer text.
     * @param expenses The checked expense values, or null to leave the saved ones as they are.
     * @param otherExpense The text typed next to "Other". Only kept while "Other" is checked.
     * @param signature The applicant's initials, or null to leave them as they are. Ignored when the scholarship
     *                  has no completion statement.
     * @param meetingDates Up to three ISO 8601 date and time values for a follow-up meeting (blank entries are
     *                     skipped), or null to leave the saved ones as they are.
     * @return Whether the save succeeded, the access status, and a message when it did not.
     */
    @AuraEnabled(cacheable=false)
    public static SaveResult saveAnswers(String sid, Map<String, String> answers, List<String> expenses, String otherExpense, String signature,
            List<String> meetingDates) {
        return saveAnswersForContact(sid, answers, expenses, otherExpense, signature, meetingDates,
                ScholarshipAppLwcService.getActiveContactId(), ScholarshipAppLwcService.getAccessStatus(sid));
    }

    /**
     * Counterpart of Save & Submit on Page 2. Saves what the applicant entered, then checks that the application
     * is complete, marks it submitted and sends the confirmation email. If the application is incomplete, the
     * entered answers stay saved and nothing is submitted. If only the confirmation email fails, the application is
     * still submitted and submitEmailFailed is true.
     *
     * @param sid The scholarship id from the "sid" URL parameter.
     * @param answers Question number ("1".."8") mapped to the answer text.
     * @param expenses The checked expense values.
     * @param otherExpense The text typed next to "Other".
     * @param signature The applicant's initials.
     * @param meetingDates Up to three ISO 8601 date and time values for a follow-up meeting. Optional.
     * @return Whether the application was submitted, the fields to highlight when it is incomplete, and a message when it was not submitted.
     */
    @AuraEnabled(cacheable=false)
    public static SaveResult submitApplication(String sid, Map<String, String> answers, List<String> expenses, String otherExpense, String signature,
            List<String> meetingDates) {
        return submitApplicationForContact(sid, answers, expenses, otherExpense, signature, meetingDates,
                ScholarshipAppLwcService.getActiveContactId(), ScholarshipAppLwcService.getAccessStatus(sid));
    }

    /**
     * Called by the LWC after lightning-file-upload has stored one or more files on the applicant record. Only
     * the files' ids are accepted; the owner, the link to the applicant, the file type and the filename are all
     * read from Salesforce here. A file that is not acceptable, or that would go over the limit of 10 documents,
     * is deleted again so it does not linger on the record.
     *
     * @param sid The scholarship id from the "sid" URL parameter.
     * @param contentDocumentIds The ids of the files lightning-file-upload stored on the applicant record.
     * @return Whether every file was accepted, a message explaining each rejection, and the application's documents after the call.
     */
    @AuraEnabled(cacheable=false)
    public static SaveResult attachDocuments(String sid, List<String> contentDocumentIds) {
        return attachDocumentsForContact(sid, contentDocumentIds, ScholarshipAppLwcService.getActiveContactId(), ScholarshipAppLwcService.getAccessStatus(sid));
    }

    /**
     * Removes one of the application's documents. A file the applicant owns is deleted; a file they do not own
     * only has its link to the application removed.
     *
     * @param sid The scholarship id from the "sid" URL parameter.
     * @param contentDocumentId The id of the document to remove.
     * @return Whether the document was removed, a message when it was not, and the application's documents after the call.
     */
    @AuraEnabled(cacheable=false)
    public static SaveResult deleteDocument(String sid, String contentDocumentId) {
        return deleteDocumentForContact(sid, contentDocumentId, ScholarshipAppLwcService.getActiveContactId(), ScholarshipAppLwcService.getAccessStatus(sid));
    }

    @TestVisible
    private static PageData buildPageData(String sid, Id contactId, ScholarshipAppLwcService.AccessResult access) {
        PageData data = new PageData();
        data.status = access.status;

        Scholarship__c scholarship = ScholarshipAppLwcService.getScholarshipInfo(sid);
        if (scholarship == null) {
            data.status = ScholarshipAppLwcService.STATUS_NOT_FOUND;
            return data;
        }

        data.scholarshipName = scholarship.Name;

        // Nothing else is needed when the LWC is going to redirect.
        if (access.status != ScholarshipAppLwcService.STATUS_OPEN) {
            return data;
        }
        if (!ScholarshipAppLwcService.isEmergencyGrant(scholarship)) {
            data.status = STATUS_NOT_EMERGENCY_GRANT;
            return data;
        }

        Scholarship_Applicant__c applicant = existingConfirmedApplicant(scholarship, contactId);
        if (applicant == null) {
            data.status = STATUS_CRITERIA_REQUIRED;
            return data;
        }

        data.applicantId = applicant.Id;

        for (Integer n = 1; n <= QUESTION_COUNT; n++) {
            String prompt = (String) scholarship.get('Question_' + n + '_Text__c');
            if (String.isNotBlank(prompt)) {
                Question question = new Question();
                question.questionNumber = n;
                question.promptHtml = prompt;
                question.answer = (String) applicant.get('Question_' + n + '_Answer__c');
                data.questions.add(question);
            }
        }

        data.expenseOptions = expenseOptions(scholarship);
        ExpenseSelection saved = parseExpenses(applicant.Emergency_Grant_Eligible_Expenses__c, data.expenseOptions);
        data.selectedExpenses = saved.selected;
        data.otherExpense = saved.other;

        for (Datetime meetingDate : parseMeetingDates(applicant.Emergency_Grant_Meeting_Dates__c)) {
            data.meetingDates.add(meetingDate.formatGmt('yyyy-MM-dd\'T\'HH:mm:ss.SSS\'Z\''));
        }

        data.allowDocuments = allowsDocuments(scholarship);
        if (data.allowDocuments) {
            for (String extension : ALLOWED_FILE_EXTENSIONS) {
                data.allowedFileExtensions.add('.' + extension);
            }
            data.documents = listDocuments(applicant.Id);
        }

        if (String.isNotBlank(scholarship.Completion_Statement__c)) {
            data.completionStatementHtml = scholarship.Completion_Statement__c;
            data.signature = applicant.Signature__c;
        }
        return data;
    }

    @TestVisible
    private static SaveResult saveAnswersForContact(String sid, Map<String, String> answers, List<String> expenses, String otherExpense,
            String signature, List<String> meetingDates, Id contactId, ScholarshipAppLwcService.AccessResult access) {
        SaveResult result = new SaveResult();
        RequestContext context = openContext(sid, contactId, access, result);
        if (context == null) {
            return result;
        }
        Scholarship__c scholarship = context.scholarship;

        // Update a record that carries only the fields this page owns, so no other applicant data is touched.
        Scholarship_Applicant__c toUpdate = new Scholarship_Applicant__c(Id = context.applicant.Id);
        Boolean hasChanges = false;
        Integer recognizedAnswers = 0;
        List<String> errors = new List<String>();

        Map<String, String> submitted = answers == null ? new Map<String, String>() : answers;
        List<String> keys = new List<String>(submitted.keySet());
        keys.sort();
        for (String key : keys) {
            Integer n = parseNumber(key);
            // Ignore anything that is not one of this scholarship's questions.
            if (n == null || n < 1 || n > QUESTION_COUNT || String.isBlank((String) scholarship.get('Question_' + n + '_Text__c'))) {
                continue;
            }
            recognizedAnswers++;
            String answer = submitted.get(key);
            if (answer != null && answer.length() > MAX_ANSWER_LENGTH) {
                errors.add('The answer to question ' + n + ' is too long (maximum ' + MAX_ANSWER_LENGTH + ' characters).');
                continue;
            }
            toUpdate.put('Question_' + n + '_Answer__c', String.isBlank(answer) ? null : answer);
            hasChanges = true;
        }

        // Null leaves the saved expenses as they are.
        if (expenses != null) {
            String other = cleanOtherExpense(otherExpense);
            if (other != null && other.length() > MAX_OTHER_EXPENSE_LENGTH) {
                errors.add('The other expense is too long (maximum ' + MAX_OTHER_EXPENSE_LENGTH + ' characters).');
            } else {
                toUpdate.Emergency_Grant_Eligible_Expenses__c = buildExpenses(expenses, other, expenseOptions(scholarship));
                hasChanges = true;
            }
        }

        // The initials are only asked for when the scholarship has a completion statement. Null leaves them as they are.
        if (signature != null && String.isNotBlank(scholarship.Completion_Statement__c)) {
            String initials = trimToNull(signature);
            if (initials != null && initials.length() > MAX_SIGNATURE_LENGTH) {
                errors.add('The initials are too long (maximum ' + MAX_SIGNATURE_LENGTH + ' characters).');
            } else {
                toUpdate.put('Signature__c', initials);
                hasChanges = true;
            }
        }

        // Null leaves the saved meeting dates as they are.
        if (meetingDates != null) {
            List<String> lines = new List<String>();
            Integer count = Math.min(meetingDates.size(), MEETING_DATE_COUNT);
            for (Integer i = 0; i < count; i++) {
                if (String.isBlank(meetingDates[i])) {
                    continue;
                }
                Datetime meetingDate = parseIsoDatetime(meetingDates[i]);
                if (meetingDate == null) {
                    errors.add('Meeting date ' + (i + 1) + ' is not a valid date and time.');
                } else {
                    lines.add(formatMeetingDate(meetingDate));
                }
            }
            toUpdate.Emergency_Grant_Meeting_Dates__c = lines.isEmpty() ? null : String.join(lines, '\n');
            hasChanges = true;
        }

        // Answers were sent but none belong to this scholarship: report it instead of silently saving nothing.
        if (!submitted.isEmpty() && recognizedAnswers == 0) {
            result.message = 'Your answers could not be saved. Please refresh the page and try again.';
            return result;
        }

        if (!errors.isEmpty()) {
            result.message = String.join(errors, ' ');
            return result;
        }

        if (hasChanges) {
            try {
                update as system toUpdate;
            } catch (DmlException ex) {
                result.message = 'Scholarship not saved: ' + ex.getDmlMessage(0);
                return result;
            }
        }

        result.success = true;
        return result;
    }

    @TestVisible
    private static SaveResult submitApplicationForContact(String sid, Map<String, String> answers, List<String> expenses, String otherExpense,
            String signature, List<String> meetingDates, Id contactId, ScholarshipAppLwcService.AccessResult access) {
        // Save first, exactly as Save & Finish Later does, so the applicant's work is kept even if the application is incomplete.
        SaveResult result = saveAnswersForContact(sid, answers, expenses, otherExpense, signature, meetingDates, contactId, access);
        if (!result.success) {
            return result;
        }
        result.success = false;

        // Read the application back, so the check is made on what is actually stored.
        RequestContext context = openContext(sid, contactId, access, result);
        if (context == null) {
            return result;
        }

        SubmitCheck check = validateForSubmit(context.scholarship, context.applicant);
        if (!check.messages.isEmpty()) {
            result.message = String.join(check.messages, ' ');
            result.invalidFields = check.invalidFields;
            return result;
        }

        Scholarship_Applicant__c completion = new Scholarship_Applicant__c(Id = context.applicant.Id);
        completion.Scholarship_Complete__c = true;
        completion.Scholarship_Status__c = APPLICANT_STATUS_SUBMITTED;
        completion.Scholarship_Date_Submitted__c = Datetime.now();
        try {
            update as system completion;
        } catch (DmlException ex) {
            System.debug('Upsert Applicant exception: ' + ex.getMessage());
            result.message = 'Your application could not be submitted: ' + ex.getDmlMessage(0);
            return result;
        }

        result.success = true;
        result.submitEmailFailed = !sendSubmitEmail(context);
        return result;
    }

    @TestVisible
    private static SaveResult attachDocumentsForContact(String sid, List<String> contentDocumentIds, Id contactId,
            ScholarshipAppLwcService.AccessResult access) {
        SaveResult result = new SaveResult();
        RequestContext context = openContext(sid, contactId, access, result);
        if (context == null) {
            return result;
        }
        Id applicantId = context.applicant.Id;

        List<Id> documentIds = new List<Id>();
        Set<Id> seen = new Set<Id>();
        for (String value : contentDocumentIds == null ? new List<String>() : contentDocumentIds) {
            Id documentId = toId(value);
            if (documentId != null && seen.add(documentId)) {
                documentIds.add(documentId);
            }
        }
        if (documentIds.isEmpty()) {
            result.message = MSG_FILE_NOT_FOUND;
            result.documents = listDocuments(applicantId);
            return result;
        }

        // Only the running user's own files that are linked to their applicant record can be accepted. Nothing
        // about them is taken from the client, so another user's file or another record's file cannot be attached.
        Map<Id, ContentVersion> versions = ownedLinkedVersions(documentIds, applicantId);
        Boolean allowed = allowsDocuments(context.scholarship);
        Integer slots = MAX_DOCUMENTS - listDocuments(applicantId).size();

        List<String> problems = new List<String>();
        List<ContentDocument> renames = new List<ContentDocument>();
        Set<Id> toDiscard = new Set<Id>();
        Boolean limitReported = false;
        for (Id documentId : documentIds) {
            ContentVersion version = versions.get(documentId);
            if (version == null) {
                if (!problems.contains(MSG_FILE_NOT_FOUND)) {
                    problems.add(MSG_FILE_NOT_FOUND);
                }
                continue;
            }
            // Already accepted earlier, for example when the same upload is confirmed twice.
            if (version.Title != null && version.Title.startsWith(DOCUMENT_PREFIX)) {
                continue;
            }
            // From here on the file is verified to be this user's, so an unacceptable one can safely be removed.
            if (!allowed) {
                toDiscard.add(documentId);
                if (!problems.contains('Document upload is not available for this application.')) {
                    problems.add('Document upload is not available for this application.');
                }
                continue;
            }
            String extension = version.FileExtension == null ? '' : version.FileExtension.toLowerCase();
            if (!ALLOWED_FILE_EXTENSIONS.contains(extension)) {
                toDiscard.add(documentId);
                problems.add('"' + displayName(version) + '" was not added. Please upload ' + allowedExtensionsText() + ' files.');
                continue;
            }
            if (slots <= 0) {
                toDiscard.add(documentId);
                if (!limitReported) {
                    problems.add('You can upload up to ' + MAX_DOCUMENTS + ' documents. Remove one to add another.');
                    limitReported = true;
                }
                continue;
            }
            renames.add(new ContentDocument(Id = documentId, Title = (DOCUMENT_PREFIX + version.Title).left(255)));
            slots--;
        }

        if (!renames.isEmpty()) {
            try {
                update renames;
            } catch (DmlException ex) {
                for (ContentDocument renamed : renames) {
                    toDiscard.add(renamed.Id);
                }
                problems.add('Error uploading documents. ' + ex.getDmlMessage(0));
            }
        }
        discardFiles(toDiscard);

        result.documents = listDocuments(applicantId);
        result.success = problems.isEmpty();
        result.message = problems.isEmpty() ? null : String.join(problems, ' ');
        return result;
    }

    @TestVisible
    private static SaveResult deleteDocumentForContact(String sid, String contentDocumentId, Id contactId,
            ScholarshipAppLwcService.AccessResult access) {
        SaveResult result = new SaveResult();
        RequestContext context = openContext(sid, contactId, access, result);
        if (context == null) {
            return result;
        }
        Id applicantId = context.applicant.Id;

        Id documentId = toId(contentDocumentId);
        List<ContentDocumentLink> links = new List<ContentDocumentLink>();
        if (documentId != null) {
            links = [
                    SELECT Id, ContentDocumentId, ContentDocument.OwnerId
                    FROM ContentDocumentLink
                    WHERE LinkedEntityId = :applicantId
                    AND ContentDocumentId = :documentId
                    AND ContentDocument.Title LIKE :DOCUMENT_TITLE_PATTERN
                    WITH SYSTEM_MODE
            ];
        }
        if (links.isEmpty()) {
            result.message = MSG_FILE_NOT_FOUND;
            result.documents = listDocuments(applicantId);
            return result;
        }

        try {
            if (links[0].ContentDocument.OwnerId == UserInfo.getUserId()) {
                delete [SELECT Id FROM ContentDocument WHERE Id = :documentId];
            } else {
                // A file the applicant does not own cannot be deleted, so only its link to the application is removed.
                delete as system links;
            }
        } catch (DmlException ex) {
            result.message = 'The document could not be deleted. ' + ex.getDmlMessage(0);
            result.documents = listDocuments(applicantId);
            return result;
        }

        result.success = true;
        result.documents = listDocuments(applicantId);
        return result;
    }

    /**
     * The completeness rules for Save & Submit: every question the scholarship asks is required, at least one
     * expense is required (when the scholarship offers any) and "Other" needs its text, and the initials are
     * required when the scholarship has a completion statement. Documents are optional.
     *
     * @param scholarship The scholarship being applied for.
     * @param applicant The applicant as stored.
     * @return The messages and the fields to highlight; both are empty when the application is complete.
     */
    @TestVisible
    private static SubmitCheck validateForSubmit(Scholarship__c scholarship, Scholarship_Applicant__c applicant) {
        SubmitCheck check = new SubmitCheck();

        for (Integer n = 1; n <= QUESTION_COUNT; n++) {
            if (String.isNotBlank((String) scholarship.get('Question_' + n + '_Text__c')) && String.isBlank((String) applicant.get('Question_' + n + '_Answer__c'))) {
                check.invalidFields.add('question:' + n);
                check.messages.add('Please answer question ' + n + '.');
            }
        }

        // The expense question is only asked when the scholarship offers at least one expense.
        List<String> options = expenseOptions(scholarship);
        ExpenseSelection saved = parseExpenses(applicant.Emergency_Grant_Eligible_Expenses__c, options);
        if (!options.isEmpty() && saved.selected.isEmpty()) {
            check.invalidFields.add('expenses');
            check.messages.add('Please select at least one expense.');
        } else if (saved.selected.contains(OTHER_EXPENSE) && String.isBlank(saved.other)) {
            check.invalidFields.add('expensesOther');
            check.messages.add('Please describe the other expense.');
        }

        if (String.isNotBlank(scholarship.Completion_Statement__c) && String.isBlank(applicant.Signature__c)) {
            check.invalidFields.add('signature');
            check.messages.add('Please enter your initials to agree to the statement.');
        }
        return check;
    }

    /**
     * Sends the "application submitted" confirmation to the applicant. The application is already submitted at
     * this point, so a failure only produces a warning for the applicant.
     *
     * @param context The scholarship and the applicant.
     * @return True if the email was sent, false if the template, the sender or the address is missing or it could not be sent.
     */
    private static Boolean sendSubmitEmail(RequestContext context) {
        String templateId = context.scholarship.Submit_Scholarship_Email_Template_Id__c;
        String fromAddressId = context.scholarship.Org_Wide_Email_Id__c;
        String toAddress = context.applicant.Contact__r == null ? null : context.applicant.Contact__r.Email;
        if (String.isBlank(templateId) || String.isBlank(fromAddressId) || String.isBlank(toAddress)) {
            System.debug('Send Submit Email exception: no Org_Wide_Email_Id__c, Submit_Scholarship_Email_Template_Id__c or applicant email');
            return false;
        }
        try {
            ScholarshipAppLwcService.EmailUtilities emailBuilder = new ScholarshipAppLwcService.EmailUtilities();
            emailBuilder.sendCreatedEmails(new List<Messaging.SingleEmailMessage>{
                    emailBuilder.createEmail(templateId, fromAddressId, context.applicant.Id, context.applicant.Contact__c, toAddress)
            });
            return true;
        } catch (Exception ex) {
            System.debug('Send Submit Email exception: ' + ex.getMessage());
            return false;
        }
    }

    /**
     * The gates every write goes through: the scholarship must exist and be open for this user, it must be an
     * Emergency Grant, and the applicant must already exist with the criteria confirmed. When a request is
     * refused, result.status and result.message explain why and null is returned.
     *
     * @param sid The scholarship id from the "sid" URL parameter.
     * @param contactId The running user's Contact id, or null if the user has none.
     * @param access The access status for this scholarship and user.
     * @param result Filled in with the status and a message when the request is refused.
     * @return The scholarship and the confirmed applicant, or null when the request is refused.
     */
    private static RequestContext openContext(String sid, Id contactId, ScholarshipAppLwcService.AccessResult access, SaveResult result) {
        Scholarship__c scholarship = ScholarshipAppLwcService.getScholarshipInfo(sid);
        if (scholarship == null) {
            result.status = ScholarshipAppLwcService.STATUS_NOT_FOUND;
            result.message = 'Scholarship not found.';
            return null;
        }

        result.status = access.status;
        if (access.status != ScholarshipAppLwcService.STATUS_OPEN) {
            result.message = 'This scholarship is not currently available for editing.';
            return null;
        }

        if (!ScholarshipAppLwcService.isEmergencyGrant(scholarship)) {
            result.status = STATUS_NOT_EMERGENCY_GRANT;
            result.message = 'This page is only for Emergency Grant applications.';
            return null;
        }

        Scholarship_Applicant__c applicant = existingConfirmedApplicant(scholarship, contactId);
        if (applicant == null) {
            result.status = STATUS_CRITERIA_REQUIRED;
            result.message = MSG_CRITERIA_REQUIRED;
            return null;
        }

        RequestContext context = new RequestContext();
        context.scholarship = scholarship;
        context.applicant = applicant;
        return context;
    }

    /**
     * The running user's in-progress applicant for this scholarship (the most recently started one that is not
     * submitted), only if it already exists and the criteria were confirmed on Page 1. Returns null otherwise,
     * including when every application is submitted or the user has no Contact.
     *
     * @param scholarship The scholarship being applied for.
     * @param contactId The running user's Contact id, or null if the user has none.
     * @return The confirmed applicant, or null.
     */
    private static Scholarship_Applicant__c existingConfirmedApplicant(Scholarship__c scholarship, Id contactId) {
        if (contactId == null) {
            return null;
        }
        Scholarship_Applicant__c applicant = ScholarshipAppLwcService.getApplicantForContact(scholarship.Id, contactId);
        if (applicant == null || applicant.Id == null || applicant.Confirmed_Criteria__c != true) {
            return null;
        }
        return applicant;
    }

    private static Boolean allowsDocuments(Scholarship__c scholarship) {
        return scholarship.Emergency_Grant_Upload_Documents__c == true;
    }

    /**
     * The expenses an applicant can check: the values selected on the scholarship's Emergency Grant Eligible
     * Expenses, in picklist order. When none are selected, no expenses are offered and the question is not shown.
     *
     * @param scholarship The scholarship being applied for.
     * @return The expense values to show as checkboxes, empty when none are selected on the scholarship.
     */
    @TestVisible
    private static List<String> expenseOptions(Scholarship__c scholarship) {
        List<String> options = new List<String>();
        String selectedOnScholarship = scholarship.Emergency_Grant_Eligible_Expenses__c;
        if (String.isBlank(selectedOnScholarship)) {
            return options;
        }

        Set<String> chosen = new Set<String>();
        for (String value : selectedOnScholarship.split(';')) {
            chosen.add(value.trim());
        }

        for (Schema.PicklistEntry entry : Scholarship__c.Emergency_Grant_Eligible_Expenses__c.getDescribe().getPicklistValues()) {
            if (entry.isActive() && chosen.contains(entry.getValue())) {
                options.add(entry.getValue());
            }
        }
        return options;
    }

    /**
     * Splits the text saved on the applicant back into the checked values and the "Other" text. Values that are
     * no longer offered are dropped.
     *
     * @param stored The saved text: values joined with ";", with "Other" saved as "Other: the typed text".
     * @param options The expenses currently offered.
     * @return The checked values and the "Other" text.
     */
    @TestVisible
    private static ExpenseSelection parseExpenses(String stored, List<String> options) {
        ExpenseSelection selection = new ExpenseSelection();
        if (String.isBlank(stored)) {
            return selection;
        }
        for (String part : stored.split(';')) {
            String item = part.trim();
            if (String.isBlank(item)) {
                continue;
            }
            String otherPrefix = OTHER_EXPENSE + ': ';
            if (item == OTHER_EXPENSE || item.startsWith(otherPrefix)) {
                if (options.contains(OTHER_EXPENSE) && !selection.selected.contains(OTHER_EXPENSE)) {
                    selection.selected.add(OTHER_EXPENSE);
                    selection.other = item.startsWith(otherPrefix) ? trimToNull(item.substring(otherPrefix.length())) : null;
                }
            } else if (options.contains(item) && !selection.selected.contains(item)) {
                selection.selected.add(item);
            }
        }
        return selection;
    }

    /**
     * The text to save on the applicant. Only offered values are kept, in picklist order, and the "Other" text is
     * only kept while "Other" is checked.
     *
     * @param selected The checked values sent by the client.
     * @param other The cleaned text typed next to "Other", or null.
     * @param options The expenses currently offered.
     * @return The values joined with ";", or null when nothing is checked.
     */
    @TestVisible
    private static String buildExpenses(List<String> selected, String other, List<String> options) {
        Set<String> chosen = new Set<String>(selected);
        List<String> parts = new List<String>();
        for (String option : options) {
            if (!chosen.contains(option)) {
                continue;
            }
            parts.add(option == OTHER_EXPENSE && other != null ? OTHER_EXPENSE + ': ' + other : option);
        }
        return parts.isEmpty() ? null : String.join(parts, ';');
    }

    /**
     * The "Other" text as it is saved: trimmed, on one line, and without the ";" that separates the saved values.
     *
     * @param value The text the applicant typed.
     * @return The cleaned text, or null when it is empty.
     */
    private static String cleanOtherExpense(String value) {
        if (String.isBlank(value)) {
            return null;
        }
        return trimToNull(value.replaceAll('[\\r\\n]+', ' ').replace(';', ','));
    }

    /**
     * A meeting date as it is saved: the Central Time wall clock time with "CST" or "CDT", for example
     * "12/15/2026 10:00 AM CST". Seconds are dropped.
     *
     * @param moment The moment the applicant picked.
     * @return The text to save.
     */
    @TestVisible
    private static String formatMeetingDate(Datetime moment) {
        Integer offsetMillis = TimeZone.getTimeZone(CENTRAL_TIME_ZONE).getOffset(moment);
        // The Central wall clock time, read with the GMT methods so the running user's time zone plays no part.
        Datetime wallClock = moment.addSeconds(offsetMillis / 1000);
        Integer hour = wallClock.hourGmt();
        Integer hour12 = Math.mod(hour, 12) == 0 ? 12 : Math.mod(hour, 12);
        // Built by hand rather than with the "a" and "z" patterns, whose text can depend on the user's locale.
        return wallClock.formatGmt('MM/dd/yyyy') + ' ' + hour12 + ':' + wallClock.formatGmt('mm')
                + (hour < 12 ? ' AM ' : ' PM ') + (offsetMillis == -5 * 3600000 ? 'CDT' : 'CST');
    }

    /**
     * Reads one saved meeting date back into the moment it stands for.
     *
     * @param text One line written by formatMeetingDate.
     * @return The moment, or null when the text is not in that format.
     */
    @TestVisible
    private static Datetime parseMeetingDate(String text) {
        if (String.isBlank(text)) {
            return null;
        }
        Matcher match = MEETING_DATE_PATTERN.matcher(text.trim());
        if (!match.matches()) {
            return null;
        }
        Integer month = Integer.valueOf(match.group(1));
        Integer day = Integer.valueOf(match.group(2));
        Integer year = Integer.valueOf(match.group(3));
        Integer hour = Integer.valueOf(match.group(4));
        Integer minute = Integer.valueOf(match.group(5));
        if (month < 1 || month > 12 || day < 1 || day > Date.daysInMonth(year, month) || hour < 1 || hour > 12 || minute > 59) {
            return null;
        }
        Integer hour24 = Math.mod(hour, 12) + (match.group(6) == 'PM' ? 12 : 0);
        Integer offsetHours = match.group(7) == 'CDT' ? -5 : -6;
        return Datetime.newInstanceGmt(year, month, day, hour24, minute, 0).addHours(-offsetHours);
    }

    /**
     * The saved meeting dates, in the order they were saved. Lines that cannot be read are skipped.
     *
     * @param stored The saved text, one meeting date per line.
     * @return The moments, at most MEETING_DATE_COUNT of them.
     */
    @TestVisible
    private static List<Datetime> parseMeetingDates(String stored) {
        List<Datetime> meetingDates = new List<Datetime>();
        if (String.isBlank(stored)) {
            return meetingDates;
        }
        for (String line : stored.split('\\r?\\n')) {
            Datetime meetingDate = parseMeetingDate(line);
            if (meetingDate != null && meetingDates.size() < MEETING_DATE_COUNT) {
                meetingDates.add(meetingDate);
            }
        }
        return meetingDates;
    }

    /**
     * Reads a date and time sent by lightning-input type="datetime", such as "2026-12-15T16:00:00.000Z".
     *
     * @param value The ISO 8601 text.
     * @return The moment, or null when the text is not a valid ISO 8601 date and time.
     */
    @TestVisible
    private static Datetime parseIsoDatetime(String value) {
        try {
            return (Datetime) JSON.deserialize(JSON.serialize(value.trim()), Datetime.class);
        } catch (Exception ex) {
            return null;
        }
    }

    /**
     * The application's documents: the files on the applicant record whose title starts with "EmergencyGrantDoc_".
     *
     * @param applicantId The applicant record.
     * @return The documents, with the name the applicant gave each file.
     */
    private static List<DocumentInfo> listDocuments(Id applicantId) {
        List<DocumentInfo> documents = new List<DocumentInfo>();
        for (ContentDocumentLink link : [
                SELECT ContentDocumentId, ContentDocument.Title, ContentDocument.FileExtension
                FROM ContentDocumentLink
                WHERE LinkedEntityId = :applicantId
                AND ContentDocument.Title LIKE :DOCUMENT_TITLE_PATTERN
                WITH SYSTEM_MODE
        ]) {
            DocumentInfo info = new DocumentInfo();
            info.documentId = link.ContentDocumentId;
            String name = link.ContentDocument.Title.substring(DOCUMENT_PREFIX.length());
            info.filename = String.isBlank(link.ContentDocument.FileExtension) ? name : name + '.' + link.ContentDocument.FileExtension;
            documents.add(info);
        }
        return documents;
    }

    /**
     * The latest version of each file that is owned by the running user and linked to the given record.
     *
     * @param documentIds The ContentDocument ids to look up.
     * @param linkedEntityId The record the files must be linked to.
     * @return The latest versions by ContentDocument id; a file that is not the user's or not linked is left out.
     */
    private static Map<Id, ContentVersion> ownedLinkedVersions(List<Id> documentIds, Id linkedEntityId) {
        Set<Id> linked = new Set<Id>();
        for (ContentDocumentLink link : [
                SELECT ContentDocumentId
                FROM ContentDocumentLink
                WHERE LinkedEntityId = :linkedEntityId
                AND ContentDocumentId IN :documentIds
                WITH SYSTEM_MODE
        ]) {
            linked.add(link.ContentDocumentId);
        }

        Map<Id, ContentVersion> owned = new Map<Id, ContentVersion>();
        if (linked.isEmpty()) {
            return owned;
        }
        for (ContentVersion version : [
                SELECT Id, ContentDocumentId, Title, PathOnClient, FileExtension, ContentDocument.OwnerId
                FROM ContentVersion
                WHERE ContentDocumentId IN :linked
                AND IsLatest = TRUE
                WITH SYSTEM_MODE
        ]) {
            if (version.ContentDocument.OwnerId == UserInfo.getUserId()) {
                owned.put(version.ContentDocumentId, version);
            }
        }
        return owned;
    }

    private static void discardFiles(Set<Id> documentIds) {
        if (documentIds.isEmpty()) {
            return;
        }
        try {
            delete [SELECT Id FROM ContentDocument WHERE Id IN :documentIds AND OwnerId = :UserInfo.getUserId()];
        } catch (DmlException ex) {
            System.debug('Could not remove rejected document: ' + ex.getMessage());
        }
    }

    /**
     * The name the applicant's file had on their computer, for messages.
     *
     * @param version The uploaded file's latest version.
     * @return The filename, without any folder path.
     */
    private static String displayName(ContentVersion version) {
        String name = String.isNotBlank(version.PathOnClient)
                ? version.PathOnClient
                : version.Title + (String.isBlank(version.FileExtension) ? '' : '.' + version.FileExtension);
        if (name.contains('/')) {
            name = name.substringAfterLast('/');
        }
        if (name.contains('\\')) {
            name = name.substringAfterLast('\\');
        }
        return name;
    }

    /**
     * For example ".pdf, .doc, .docx, .txt, .rtf, .jpg, .jpeg, or .png".
     *
     * @return The allowed file extensions as readable text.
     */
    private static String allowedExtensionsText() {
        List<String> dotted = new List<String>();
        for (String extension : ALLOWED_FILE_EXTENSIONS) {
            dotted.add('.' + extension);
        }
        String last = dotted.remove(dotted.size() - 1);
        return String.join(dotted, ', ') + ', or ' + last;
    }

    private static Integer parseNumber(String key) {
        return String.isNotBlank(key) && key.trim().isNumeric() ? Integer.valueOf(key.trim()) : null;
    }

    private static Id toId(String value) {
        if (String.isBlank(value)) {
            return null;
        }
        try {
            return Id.valueOf(value.trim());
        } catch (Exception ex) {
            return null;
        }
    }

    private static String trimToNull(String value) {
        return String.isBlank(value) ? null : value.trim();
    }
}
