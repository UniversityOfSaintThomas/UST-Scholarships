/**
 * Cookie-free, parameter-driven service layer for the Scholarship LWCs on the Experience Cloud site.
 *
 * Every method here takes the scholarship id (the "sid" URL parameter) explicitly and never touches
 * ApexPages.currentPage(), cookies or PageReference. The applicant's Contact is always derived on the
 * server from the running user, never accepted from the client.
 *
 * This class does not depend on ScholarshipSharedUtilities, which the VF pages still use and which is left
 * untouched. The few shared helpers the LWCs need (the running user's Contact, the applicant lookup, the
 * open/close check, Central Time and the email helpers) are copied here, so ScholarshipSharedUtilities can be
 * deleted together with the VF pages.
 */
public with sharing class ScholarshipAppLwcService {

    public static final String STATUS_NOT_FOUND = 'NOT_FOUND';
    public static final String STATUS_NOT_YET_OPEN = 'NOT_YET_OPEN';
    public static final String STATUS_CLOSED = 'CLOSED';
    public static final String STATUS_COMPLETE = 'COMPLETE';
    public static final String STATUS_OPEN = 'OPEN';

    // DeveloperName of the Scholarship__c record type whose applicants use the Emergency Grant page instead of Page 2.
    public static final String EMERGENCY_GRANT_RECORD_TYPE = 'Emergency_Grant';

    /**
     * Simple status returned in place of the PageReference used by the VF flow. The LWC decides
     * where to navigate based on status.
     */
    public class AccessResult {
        @AuraEnabled public String status;
        @AuraEnabled public String scholarshipRecordId;
        @AuraEnabled public String scholarshipName;
        @AuraEnabled public String displayOpenDateTime;
        @AuraEnabled public String displayCloseDateTime;
    }

    /**
     * Pure read of the scholarship for an sid. Returns null when sid is blank or unknown.
     *
     * @param sid The scholarship id from the "sid" URL parameter.
     * @return The scholarship, or null when sid is blank or unknown.
     */
    @AuraEnabled(cacheable=true)
    public static Scholarship__c getScholarshipInfo(String sid) {
        return new ScholarshipReader().getBySid(sid);
    }

    /**
     * The running user's applicant record for a scholarship, or a new unsaved record if none exists.
     * Not cacheable: the result is user specific and changes after every save.
     *
     * @param scholarshipRecordId The Scholarship__c record id.
     * @return The running user's applicant record, or a new unsaved record if none exists.
     */
    @AuraEnabled(cacheable=false)
    public static Scholarship_Applicant__c getApplicantInfo(Id scholarshipRecordId) {
        return getApplicantForContact(scholarshipRecordId, getActiveContactId());
    }

    /**
     * Whether the running user may work on this scholarship right now, and if not, why.
     * Not cacheable: depends on the current time and on the applicant's current record.
     *
     * @param sid The scholarship id from the "sid" URL parameter.
     * @return The access status with the scholarship's name and its open and close times in Central Time.
     */
    @AuraEnabled(cacheable=false)
    public static AccessResult getAccessStatus(String sid) {
        return evaluateAccess(sid, getActiveContactId());
    }

    /**
     * Open/close check on a scholarship, using the same Central Time logic as the VF flow.
     *
     * @param scholarship The scholarship to check.
     * @return True when the scholarship is open right now.
     */
    public static Boolean isScholarshipOpen(Scholarship__c scholarship) {
        Boolean scholarshipOpen = false;
        if (scholarship != null) {
            Map<String, Datetime> openCloseDatetime = scholarshipOpenCloseDatetime(scholarship);
            Datetime openDatetime = openCloseDatetime.get('Open');
            Datetime closeDatetime = openCloseDatetime.get('Close');
            Datetime nowCentral = adjustForCentralTime(Datetime.now());
            if (openDatetime <= nowCentral && closeDatetime >= nowCentral) {
                scholarshipOpen = true;
            }
        }
        return scholarshipOpen;
    }

    /**
     * The scholarship's open and close moments, combining the date and the time fields when both are set.
     *
     * @param scholarship The scholarship to read.
     * @return A map with the keys "Open" and "Close", each possibly null.
     */
    public static Map<String, Datetime> scholarshipOpenCloseDatetime(Scholarship__c scholarship) {
        Datetime openDatetime = scholarship.Open_Date__c;
        if (scholarship.Open_Date__c != null && scholarship.Open_Time__c != null) {
            openDatetime = Datetime.newInstanceGmt(scholarship.Open_Date__c, scholarship.Open_Time__c);
        }

        Datetime closeDatetime = scholarship.Close_Date__c;
        if (scholarship.Close_Date__c != null && scholarship.Close_Time__c != null) {
            closeDatetime = Datetime.newInstanceGmt(scholarship.Close_Date__c, scholarship.Close_Time__c);
        }

        return new Map<String, Datetime>{'Open' => openDatetime, 'Close' => closeDatetime};
    }

    /**
     * Shifts a moment by the Central Time offset, so it can be compared with the open and close moments, which
     * are stored as Central Time wall clock values.
     *
     * @param dt The moment to shift.
     * @return The moment moved by the America/Chicago offset.
     */
    public static Datetime adjustForCentralTime(Datetime dt) {
        TimeZone centralTime = TimeZone.getTimeZone('America/Chicago');
        return dt.addSeconds(centralTime.getOffset(dt) / 1000);
    }

    /**
     * Whether the scholarship is an Emergency Grant. Those applicants answer the Emergency Grant page after
     * Page 1 instead of Page 2.
     *
     * @param scholarship A scholarship read by getScholarshipInfo, which includes its record type.
     * @return True when the scholarship's record type is Emergency Grant.
     */
    public static Boolean isEmergencyGrant(Scholarship__c scholarship) {
        return scholarship != null && scholarship.RecordType != null
                && scholarship.RecordType.DeveloperName == EMERGENCY_GRANT_RECORD_TYPE;
    }

    /**
     * The running user's Contact. Read in system context, as the VF flow did.
     *
     * @return The running user's Contact id, or null if the user has none.
     */
    public static Id getActiveContactId() {
        return new ApplicantReader().getContactId(UserInfo.getUserId());
    }

    /**
     * A scholarship open or close moment as text in the given time zone, for example
     * "Monday May 04, 2026 11:59 PM CDT".
     *
     * @param scholarshipDatetime The open or close moment, as stored (Central Time wall clock value).
     * @param offSetTimeZone The time zone name to show it in, for example "America/Chicago".
     * @return The formatted moment.
     */
    public static String displayDateTimeTz(Datetime scholarshipDatetime, String offSetTimeZone) {
        TimeZone tz = TimeZone.getTimeZone(offSetTimeZone);
        Integer tzOffset = tz.getOffset(scholarshipDatetime);
        Datetime dateTimeTzOffset = scholarshipDatetime.addSeconds(-(tzOffset / 1000));
        return dateTimeTzOffset.format('EEEE MMMM dd, yyyy h:mm aa z', offSetTimeZone);
    }

    /**
     * The given Contact's applicant record for a scholarship, or a new unsaved record if there is none.
     * Read in system context but always filtered by the Contact.
     *
     * @param scholarshipRecordId The Scholarship__c record id.
     * @param contactId The applicant's Contact id.
     * @return The applicant record, a new unsaved record if none exists, or null when no scholarship id is given.
     */
    public static Scholarship_Applicant__c getApplicantForContact(Id scholarshipRecordId, Id contactId) {
        if (scholarshipRecordId == null) {
            return null;
        }
        return new ApplicantReader().getApplicant(scholarshipRecordId, contactId);
    }

    /**
     * The given Contact's most recently submitted applicant record for a scholarship. Emergency Grant applicants
     * can submit more than one application, and getApplicantForContact only returns the one still in progress, so
     * the Complete page and the access check use this to find the submitted one.
     *
     * @param scholarshipRecordId The Scholarship__c record id.
     * @param contactId The applicant's Contact id.
     * @return The newest submitted applicant record, or null when there is none.
     */
    public static Scholarship_Applicant__c getLatestSubmittedApplicant(Id scholarshipRecordId, Id contactId) {
        if (scholarshipRecordId == null || contactId == null) {
            return null;
        }
        return new ApplicantReader().getLatestSubmitted(scholarshipRecordId, contactId);
    }

    @TestVisible
    private static AccessResult evaluateAccess(String sid, Id contactId) {
        AccessResult result = new AccessResult();
        Scholarship__c scholarship = new ScholarshipReader().getBySid(sid);

        if (scholarship == null) {
            result.status = STATUS_NOT_FOUND;
            return result;
        }

        result.scholarshipRecordId = scholarship.Id;
        result.scholarshipName = scholarship.Name;

        Map<String, Datetime> openCloseDatetime = scholarshipOpenCloseDatetime(scholarship);
        Datetime openDatetime = openCloseDatetime.get('Open');
        Datetime closeDatetime = openCloseDatetime.get('Close');
        if (openDatetime != null) {
            result.displayOpenDateTime = ScholarshipAppLwcService.displayDateTimeTz(openDatetime, 'America/Chicago');
        }
        if (closeDatetime != null) {
            result.displayCloseDateTime = ScholarshipAppLwcService.displayDateTimeTz(closeDatetime, 'America/Chicago');
        }

        // Same precedence as the VF flow's checkScholarshipAccess(): a completed
        // application is routed to the Complete page even if the scholarship has since closed.
        // For an Emergency Grant the applicant is never a submitted one (see ApplicantReader.getApplicant), so while
        // the scholarship is open the student can always start another application, and once it is not open a
        // submitted application still routes to the Complete page.
        Scholarship_Applicant__c applicant = getApplicantForContact(scholarship.Id, contactId);
        if (applicant != null && applicant.Scholarship_Complete__c == true) {
            result.status = STATUS_COMPLETE;
        } else if (isScholarshipOpen(scholarship)) {
            result.status = STATUS_OPEN;
        } else if (isEmergencyGrant(scholarship) && getLatestSubmittedApplicant(scholarship.Id, contactId) != null) {
            result.status = STATUS_COMPLETE;
        } else if (openDatetime != null && openDatetime > adjustForCentralTime(Datetime.now())) {
            result.status = STATUS_NOT_YET_OPEN;
        } else {
            result.status = STATUS_CLOSED;
        }
        return result;
    }

    /**
     * Scholarship configuration is not user-owned data. The VF flow reads it in system context
     * (the lookup runs in system context, as in the VF flow), so Experience users get the same behavior
     * here without needing sharing access to every Scholarship__c record. Only this lookup runs
     * without sharing; applicant data is always filtered by the running user's own Contact.
     */
    private without sharing class ScholarshipReader {
        public Scholarship__c getBySid(String sid) {
            if (String.isBlank(sid)) {
                return null;
            }
            List<Scholarship__c> scholarships = [
                    SELECT Close_Date__c, Completion_Statement__c, Criteria_Statement__c, Description__c, Essay_1_Text__c, Essay_2_Text__c,
                            Id, Name, Open_Date__c, OwnerId, Question_1_Text__c, Question_2_Text__c, Question_3_Text__c, Question_4_Text__c,
                            Question_5_Text__c, Question_6_Text__c, Question_7_Text__c, Question_8_Text__c,
                            Recommender2_Auto_Send__c, Recommender2_Description__c, Recommender2_Question__c, Recommender2__c, Recommender_Auto_Send__c,
                            Recommender_Description__c, Recommender_Question__c, Recommender__c, Scholarship_ID__c, Short_Description__c,
                            Review_Award_Process_Description__c, Self_Report_ACT_GPA_Criteria__c, Essay_1_Allow_Upload__c, Essay_2_Allow_Upload__c,
                            Communicated_Close_Date__c, Org_Wide_Email_Id__c, Submit_Scholarship_Email_Template_Id__c, Send_Started_Scholarship_Email__c,
                            Start_Scholarship_Email_Template_Id__c, Recommender_Option__c, Recommender2_Option__c, Recommender_Email_Template_Id__c,
                            Recommender2_Email_Template_Id__c, RecordTypeId, RecordType.DeveloperName, Open_Time__c, Close_Time__c,
                            Emergency_Grant_Eligible_Expenses__c, Emergency_Grant_Upload_Documents__c
                    FROM Scholarship__c
                    WHERE Scholarship_ID__c = :sid
                    WITH SYSTEM_MODE
                    LIMIT 1
            ];
            return scholarships.isEmpty() ? null : scholarships[0];
        }
    }

    /**
     * The running user's Contact and the applicant records are read in system context, as the VF flow did, so
     * Experience users do not need sharing access to them. The applicant is always filtered by the Contact the
     * server derived from the running user, never by anything the client sent.
     */
    private without sharing class ApplicantReader {
        private final String applicantFields = 'Confirmed_Criteria__c, Declared_ACT_SAT__c, Declared_GPA__c, Essay_1_Answer__c, Essay_1_Uploaded__c, '
                + 'Essay_2_Answer__c, Essay_2_Uploaded__c, Id, Name, Question_1_Answer__c, Question_2_Answer__c, Question_3_Answer__c, '
                + 'Question_4_Answer__c, Question_5_Answer__c, Question_6_Answer__c, Question_7_Answer__c, Question_8_Answer__c, '
                + 'Recommendation2__c, Recommendation__c, Recommender2_Email__c, Recommender2_Name__c, Recommender_Email__c, '
                + 'Recommender_Name__c, Scholarship_Complete__c, Scholarship__c, Signature__c, Scholarship_Status__c, '
                + 'Essay_1_Uploaded_Orig_Filename__c, Essay_2_Uploaded_Orig_Filename__c, Scholarship_Date_Started__c, '
                + 'Scholarship_Date_Submitted__c, Recommendation2_Request_Date__c, Recommendation_Request_Date__c, Contact__c, '
                + 'Recommendation_Link__c, Recommendation_Link_2__c, Emergency_Grant_Eligible_Expenses__c, '
                + 'Emergency_Grant_Meeting_Dates__c, Contact__r.Name, Contact__r.Email, Scholarship__r.RecordType.DeveloperName';

        public Id getContactId(Id userId) {
            if (userId == null) {
                return null;
            }
            List<User> users = [
                    SELECT ContactId
                    FROM User
                    WHERE Id = :userId
                    WITH SYSTEM_MODE
            ];
            return users.isEmpty() ? null : users[0].ContactId;
        }

        /**
         * Other record types: the oldest applicant, as before. Emergency Grant: the most recently started applicant
         * that is not submitted, or a new unsaved record when every application is submitted, so the student
         * starts a new one.
         *
         * @param scholarshipRecordId The Scholarship__c record id.
         * @param contactId The applicant's Contact id.
         * @return The applicant record, a new unsaved record if there is none to continue, or null when no scholarship id is given.
         */
        public Scholarship_Applicant__c getApplicant(Id scholarshipRecordId, Id contactId) {
            if (scholarshipRecordId == null) {
                return null;
            }
            List<Scholarship_Applicant__c> applicants = query(scholarshipRecordId, contactId, '',
                    'Scholarship_Date_Started__c ASC NULLS LAST, CreatedDate ASC');
            if (applicants.isEmpty()) {
                return new Scholarship_Applicant__c();
            }
            if (applicants[0].Scholarship__r.RecordType.DeveloperName != EMERGENCY_GRANT_RECORD_TYPE) {
                return applicants[0];
            }
            List<Scholarship_Applicant__c> inProgress = query(scholarshipRecordId, contactId, 'AND Scholarship_Complete__c = FALSE',
                    'Scholarship_Date_Started__c DESC NULLS LAST, CreatedDate DESC');
            return inProgress.isEmpty() ? new Scholarship_Applicant__c() : inProgress[0];
        }

        /**
         * @param scholarshipRecordId The Scholarship__c record id.
         * @param contactId The applicant's Contact id.
         * @return The most recently submitted applicant record, or null when there is none.
         */
        public Scholarship_Applicant__c getLatestSubmitted(Id scholarshipRecordId, Id contactId) {
            List<Scholarship_Applicant__c> submitted = query(scholarshipRecordId, contactId, 'AND Scholarship_Complete__c = TRUE',
                    'Scholarship_Date_Submitted__c DESC NULLS LAST, CreatedDate DESC');
            return submitted.isEmpty() ? null : submitted[0];
        }

        /**
         * One applicant record for the Contact and scholarship. extraFilter and orderBy are always constants from
         * this class, never client input; the ids are bind variables.
         *
         * @param scholarshipRecordId The Scholarship__c record id.
         * @param contactId The applicant's Contact id.
         * @param extraFilter An additional WHERE condition starting with AND, or an empty string.
         * @param orderBy The ORDER BY clause, without the keywords.
         * @return At most one applicant record.
         */
        private List<Scholarship_Applicant__c> query(Id scholarshipRecordId, Id contactId, String extraFilter, String orderBy) {
            return Database.queryWithBinds(
                    'SELECT ' + applicantFields + ' FROM Scholarship_Applicant__c'
                            + ' WHERE Contact__c = :contactId AND Scholarship__c = :scholarshipRecordId ' + extraFilter
                            + ' ORDER BY ' + orderBy + ' LIMIT 1',
                    new Map<String, Object>{'contactId' => contactId, 'scholarshipRecordId' => scholarshipRecordId},
                    AccessLevel.SYSTEM_MODE);
        }
    }

    /**
     * Builds and sends the scholarship emails from the stored email templates, and reads whether a sent email was
     * opened. Runs in system context, as the VF flow did, because Task and EmailMessage are not visible to
     * Experience users.
     */
    public without sharing class EmailUtilities {

        /**
         * Renders a stored email template for the applicant record and addresses it to one recipient.
         *
         * @param emailTemplateId The stored email template to render.
         * @param emailFromId The org wide email address to send from.
         * @param scholarshipApplicationId The applicant record the template merge fields read from.
         * @param applicantContactId The applicant's Contact, used as the template's target.
         * @param emailToAddress The address the email is sent to.
         * @return The rendered email, not yet sent.
         */
        public Messaging.SingleEmailMessage createEmail(String emailTemplateId, String emailFromId, String scholarshipApplicationId,
                String applicantContactId, String emailToAddress) {
            Messaging.SingleEmailMessage message = Messaging.renderStoredEmailTemplate(emailTemplateId, applicantContactId, scholarshipApplicationId);
            message.setTreatTargetObjectAsRecipient(false);
            message.setToAddresses(new String[]{emailToAddress});
            message.setUseSignature(false);
            message.setOrgWideEmailAddressId(emailFromId);
            message.optOutPolicy = 'FILTER';
            message.setBccSender(false);
            return message;
        }

        /**
         * @param emailsToSend The emails to send.
         */
        public void sendCreatedEmails(List<Messaging.SingleEmailMessage> emailsToSend) {
            Messaging.sendEmail(emailsToSend);
        }

        /**
         * Whether the latest email logged on the applicant record to this address was opened.
         *
         * @param scholarshipAppId The applicant record the email was logged on.
         * @param toAddress The address the email was sent to.
         * @return "Opened" when the latest email was opened, otherwise "Unopened".
         */
        public String emailStatus(String scholarshipAppId, String toAddress) {
            List<Task> tasks = [
                    SELECT Id
                    FROM Task
                    WHERE WhatId = :scholarshipAppId
                    WITH SYSTEM_MODE
            ];
            Set<Id> taskIds = new Set<Id>();
            for (Task t : tasks) {
                taskIds.add(t.Id);
            }

            List<EmailMessage> emails = [
                    SELECT Id, IsOpened
                    FROM EmailMessage
                    WHERE ActivityId IN :taskIds
                    AND ToAddress = :toAddress
                    WITH SYSTEM_MODE
                    ORDER BY CreatedDate DESC, LastModifiedDate DESC
                    LIMIT 1
            ];
            return !emails.isEmpty() && emails[0].IsOpened ? 'Opened' : 'Unopened';
        }
    }
}
