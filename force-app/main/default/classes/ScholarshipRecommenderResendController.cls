/**
 * Created by nguy0092 on 3/28/2025.
 */

/**
 * Apex controller for the scholarshipRecommenderResendLwc quick action on the Scholarship Applicant record.
 * Staff pick which recommenders to ask again; each selected recommender receives the scholarship's recommender
 * email template and the request date is set to now.
 *
 * It does not use the VF page controllers or ScholarshipSharedUtilities: the scholarship, the applicant and the
 * email helper come from ScholarshipAppLwcService.
 */
public with sharing class ScholarshipRecommenderResendController {

    /**
     * Sends the recommender request email again to the selected recommenders and records the new request date.
     * A recommender is skipped when its name or email is empty. Nothing is recorded when an email cannot be
     * built or sent.
     *
     * @param scholarshipId The scholarship's Scholarship_ID__c (the "sid" value), not its record id.
     * @param contactId The applicant's Contact id.
     * @param recommendation1 True to resend the request to recommender 1.
     * @param recommendation2 True to resend the request to recommender 2.
     * @return True when at least one request was sent and its date saved, otherwise false.
     */
    @AuraEnabled(Cacheable=false)
    public static Boolean resendRecommendation(String scholarshipId, String contactId, Boolean recommendation1, Boolean recommendation2) {
        Scholarship__c scholarship = ScholarshipAppLwcService.getScholarshipInfo(scholarshipId);
        Id applicantContactId = toId(contactId);
        if (scholarship == null || applicantContactId == null) {
            return false;
        }
        Scholarship_Applicant__c applicant = ScholarshipAppLwcService.getApplicantForContact(scholarship.Id, applicantContactId);
        if (applicant == null || applicant.Id == null) {
            return false;
        }

        ScholarshipAppLwcService.EmailUtilities emailBuilder = new ScholarshipAppLwcService.EmailUtilities();
        List<Messaging.SingleEmailMessage> emailsToSend = new List<Messaging.SingleEmailMessage>();
        Scholarship_Applicant__c requestDates = new Scholarship_Applicant__c(Id = applicant.Id);
        Datetime sentOn = Datetime.now();

        try {
            if (recommendation1 == true && String.isNotBlank(applicant.Recommender_Name__c) && String.isNotBlank(applicant.Recommender_Email__c)) {
                emailsToSend.add(emailBuilder.createEmail(scholarship.Recommender_Email_Template_Id__c, scholarship.Org_Wide_Email_Id__c,
                        applicant.Id, applicant.Contact__c, applicant.Recommender_Email__c));
                requestDates.Recommendation_Request_Date__c = sentOn;
            }
            if (recommendation2 == true && String.isNotBlank(applicant.Recommender2_Name__c) && String.isNotBlank(applicant.Recommender2_Email__c)) {
                emailsToSend.add(emailBuilder.createEmail(scholarship.Recommender2_Email_Template_Id__c, scholarship.Org_Wide_Email_Id__c,
                        applicant.Id, applicant.Contact__c, applicant.Recommender2_Email__c));
                requestDates.Recommendation2_Request_Date__c = sentOn;
            }
            if (emailsToSend.isEmpty()) {
                return false;
            }
            emailBuilder.sendCreatedEmails(emailsToSend);
        } catch (Exception ex) {
            System.debug('Recommendation Request Resent Error: ' + ex.getMessage());
            return false;
        }

        try {
            update requestDates;
        } catch (DmlException ex) {
            System.debug('Request email resent but recommendation request date not saved: ' + ex.getMessage());
            return false;
        }
        return true;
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
}
