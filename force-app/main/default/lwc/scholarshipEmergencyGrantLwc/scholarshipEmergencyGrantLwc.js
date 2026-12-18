import {api, LightningElement, wire} from "lwc";
import {CurrentPageReference, NavigationMixin} from "lightning/navigation";
import {ShowToastEvent} from "lightning/platformShowToastEvent";
import getPageData from "@salesforce/apex/ScholarshipEmergencyGrantLwcController.getPageData";
import saveAnswers from "@salesforce/apex/ScholarshipEmergencyGrantLwcController.saveAnswers";
import submitApplication from "@salesforce/apex/ScholarshipEmergencyGrantLwcController.submitApplication";
import attachDocuments from "@salesforce/apex/ScholarshipEmergencyGrantLwcController.attachDocuments";
import deleteDocument from "@salesforce/apex/ScholarshipEmergencyGrantLwcController.deleteDocument";
import {countWords, helpClass, reduceError, setPageTitle} from "c/scholarshipAppLwcUtils";
import {uploadHelpText} from "./documentHelpers";
import {errorsFromInvalidFields, OTHER_EXPENSE, validateForSave, validateForSubmit} from "./emergencyGrantValidation";

// Values returned by ScholarshipAppLwcService.getAccessStatus() plus the statuses specific to this page.
const STATUS_OPEN = "OPEN";
const STATUS_COMPLETE = "COMPLETE";
const STATUS_CLOSED = "CLOSED";
const STATUS_NOT_YET_OPEN = "NOT_YET_OPEN";
const STATUS_CRITERIA_REQUIRED = "CRITERIA_REQUIRED";
const STATUS_NOT_EMERGENCY_GRANT = "NOT_EMERGENCY_GRANT";

// The number of date and time pickers for the follow-up meeting.
const MEETING_DATE_COUNT = 3;

const MEETING_DATES_INVALID_MESSAGE = "Please correct the meeting dates and times above.";

// Same wording as the inline confirmation (without its bold "Saved:" lead-in, which is the toast title).
const SAVED_MESSAGE = "Your scholarship application has been saved and you can return to it at any time. " +
    "Your scholarship will not be submitted until you click “Save & Submit” below.";

/**
 * The page Emergency Grant applicants answer after confirming the criteria on Page 1, instead of Page 2: the
 * application questions, the expenses the applicant needs help with (with a text field for "Other") and, when the
 * scholarship allows it, up to 10 supporting documents. The scholarship is identified by the "sid" URL parameter.
 * The applicant is never chosen by the client: the Apex controller derives it from the running user. Documents are
 * stored by lightning-file-upload on the applicant record, then confirmed with the server, which checks each file
 * and enforces the limit. Save & Submit checks the application in the browser first (emergencyGrantValidation.js),
 * and the server checks it again before marking the application complete.
 * The applicant can also pick up to three dates and times for a follow-up meeting. The pickers always show Central
 * Time; the server saves the dates as Central Time text and sends them back as ISO 8601 values to fill the pickers.
 */
export default class ScholarshipEmergencyGrantLwc extends NavigationMixin(LightningElement) {

    // Experience Builder page API names. Editable in Experience Builder.
    @api previousPageName = "Scholarship_Application_Page_Lwc_1__c";
    @api standardPageName = "Scholarship_Application_Page_Lwc_2__c";
    @api closedPageName = "Scholarship_Closed_Lwc__c";
    @api completePageName = "Scholarship_Application_Complete_Lwc__c";
    @api homePageName = "Scholarship_Home_Lwc__c";

    sid;
    pageData;
    questions = [];
    expenseOptions = [];
    selectedExpenses = [];
    otherExpense = "";
    allowDocuments = false;
    maxDocuments = 10;
    documents = [];
    applicantId;
    allowedExtensions = [];
    isLoading = true;
    isSaving = false;
    isUploading = false;
    missingSid = false;
    loadError = "";
    saveError = "";
    uploadError = "";
    saveConfirmed = false;
    signature = "";
    // ISO 8601 UTC values from the pickers, one per slot; null for an empty slot.
    meetingDates = Array(MEETING_DATE_COUNT).fill(null);
    completionStatementHtml = "";
    // Problems found by Save & Submit, keyed like the server names fields, for example "question:1" or "expenses".
    submitErrors = {};

    _pageReferenceHandled = false;

    @wire(CurrentPageReference)
    handlePageReference(pageReference) {
        const sid = pageReference && pageReference.state ? pageReference.state.sid : undefined;
        if (this._pageReferenceHandled && sid === this.sid) {
            return;
        }
        this._pageReferenceHandled = true;
        this.sid = sid;
        this.loadPageData();
    }

    get hasData() {
        return !!this.pageData;
    }

    get scholarshipName() {
        return this.pageData ? this.pageData.scholarshipName : "";
    }

    get hasQuestions() {
        return this.questions.length > 0;
    }

    get displayQuestions() {
        return this.questions.map((question, index) => ({
            ...question,
            position: index + 1,
            label: `Answer to question ${question.questionNumber}`,
            wordCountLabel: `Word count: ${countWords(question.answer)}`,
            requiredClass: helpClass(this.submitErrors[`question:${question.questionNumber}`])
        }));
    }

    get hasExpenseOptions() {
        return this.expenseOptions.length > 0;
    }

    // The sections after the questions carry on the numbering.
    get expensesPosition() {
        return this.questions.length + 1;
    }

    get documentsPosition() {
        return this.questions.length + (this.hasExpenseOptions ? 1 : 0) + 1;
    }

    get meetingDatesPosition() {
        return this.documentsPosition + (this.allowDocuments ? 1 : 0);
    }

    get displayMeetingDates() {
        return this.meetingDates.map((value, index) => ({
            slot: index + 1,
            label: `Date and Time ${index + 1}`,
            value
        }));
    }

    get expenseCheckboxOptions() {
        return this.expenseOptions.map((option) => ({label: option, value: option}));
    }

    get showOtherExpense() {
        return this.selectedExpenses.includes(OTHER_EXPENSE);
    }

    get expensesHelpClass() {
        return helpClass(this.submitErrors.expenses);
    }

    get otherExpenseHelpClass() {
        return helpClass(this.submitErrors.expensesOther);
    }

    get displayDocuments() {
        return this.documents.map((document) => ({
            ...document,
            isBusy: this.isUploading
        }));
    }

    get hasDocuments() {
        return this.documents.length > 0;
    }

    get canUploadMore() {
        return this.documents.length < this.maxDocuments;
    }

    get uploadDisabled() {
        return this.isUploading || !this.canUploadMore;
    }

    get documentHelpText() {
        return uploadHelpText(this.documents.length, this.maxDocuments, this.allowedExtensions);
    }

    get hasCompletionStatement() {
        return !!this.completionStatementHtml;
    }

    get signatureHelpClass() {
        return helpClass(this.submitErrors.signature);
    }

    get hasSubmitErrors() {
        return Object.keys(this.submitErrors).length > 0;
    }

    async loadPageData() {
        this.loadError = "";
        this.saveError = "";
        this.saveConfirmed = false;
        if (!this.sid) {
            // No scholarship in the URL (for example in the Experience Builder canvas). Explain instead of
            // redirecting, so the component can be placed and previewed without leaving the page.
            this.pageData = undefined;
            this.missingSid = true;
            this.isLoading = false;
            return;
        }

        this.missingSid = false;
        this.isLoading = true;
        let redirected = false;
        try {
            const data = await getPageData({sid: this.sid});
            if (data.status !== STATUS_OPEN) {
                redirected = this.redirectForStatus(data.status);
                return;
            }
            this.pageData = data;
            setPageTitle(data.scholarshipName, "Emergency Grant");
            this.questions = (data.questions || []).map((question) => ({...question}));
            this.expenseOptions = data.expenseOptions || [];
            this.selectedExpenses = data.selectedExpenses || [];
            this.otherExpense = data.otherExpense || "";
            this.applicantId = data.applicantId;
            this.allowDocuments = !!data.allowDocuments;
            this.maxDocuments = data.maxDocuments || 10;
            this.allowedExtensions = data.allowedFileExtensions || [];
            this.documents = data.documents || [];
            this.completionStatementHtml = data.completionStatementHtml || "";
            this.signature = data.signature || "";
            const savedDates = data.meetingDates || [];
            this.meetingDates = Array.from({length: MEETING_DATE_COUNT}, (_, index) => savedDates[index] || null);
            this.submitErrors = {};
        } catch (error) {
            this.loadError = reduceError(error);
        } finally {
            // Keep the spinner up while the browser navigates away.
            this.isLoading = redirected;
        }
    }

    handleAnswerChange(event) {
        const questionNumber = Number(event.target.dataset.question);
        const answer = event.detail.value;
        this.questions = this.questions.map((question) => {
            return question.questionNumber === questionNumber ? {...question, answer} : question;
        });
        this.clearSubmitErrors(`question:${questionNumber}`);
        this.saveConfirmed = false;
    }

    handleExpensesChange(event) {
        this.selectedExpenses = event.detail.value;
        // The text only belongs to "Other", so it goes when "Other" is unchecked.
        if (!this.selectedExpenses.includes(OTHER_EXPENSE)) {
            this.otherExpense = "";
        }
        this.clearSubmitErrors("expenses", "expensesOther");
        this.saveConfirmed = false;
    }

    handleOtherExpenseChange(event) {
        this.otherExpense = event.detail.value;
        this.clearSubmitErrors("expensesOther");
        this.saveConfirmed = false;
    }

    handleSignatureChange(event) {
        this.signature = event.detail.value;
        this.clearSubmitErrors("signature");
        this.saveConfirmed = false;
    }

    handleMeetingDateChange(event) {
        const index = Number(event.target.dataset.slot) - 1;
        const meetingDates = [...this.meetingDates];
        meetingDates[index] = event.detail.value || null;
        this.meetingDates = meetingDates;
        this.saveConfirmed = false;
    }

    /**
     * Removes the Save & Submit problems shown for fields the applicant has just changed.
     *
     * @param {...string} keys Field names such as "question:1" or "expenses".
     */
    clearSubmitErrors(...keys) {
        if (keys.some((key) => this.submitErrors[key])) {
            const remaining = {...this.submitErrors};
            keys.forEach((key) => delete remaining[key]);
            this.submitErrors = remaining;
        }
    }

    /**
     * Shows the error on each date and time picker the applicant has not filled in correctly, such as text the
     * picker cannot read. Such a picker sends an empty value, so saving would quietly clear the slot.
     *
     * @returns {boolean} True when every picker holds a valid value or is empty.
     */
    meetingDatesValid() {
        const inputs = [...this.template.querySelectorAll('lightning-input[data-id="meeting-date"]')];
        // Check every picker (no short-circuit) so each bad one shows its message.
        return inputs.reduce((valid, input) => input.reportValidity() && valid, true);
    }

    /**
     * lightning-file-upload has already stored the files on the applicant record. The server checks them (owner,
     * link, file type and the limit of documents) before they count as part of the application, and removes any
     * that fail.
     */
    async handleUploadFinished(event) {
        const files = event.detail.files || [];
        if (files.length === 0) {
            return;
        }

        this.uploadError = "";
        this.isUploading = true;
        try {
            const result = await attachDocuments({
                sid: this.sid,
                contentDocumentIds: files.map((file) => file.documentId)
            });

            if (result.status !== STATUS_OPEN && !result.success) {
                this.redirectForStatus(result.status);
                return;
            }
            // The list is returned even when some files were rejected, so the page always shows what is stored.
            this.documents = result.documents || this.documents;
            if (!result.success) {
                this.uploadError = result.message;
            }
            this.saveConfirmed = false;
        } catch (error) {
            this.uploadError = reduceError(error);
        } finally {
            this.isUploading = false;
        }
    }

    async handleDeleteDocument(event) {
        const documentId = event.target.dataset.document;

        this.uploadError = "";
        this.isUploading = true;
        try {
            const result = await deleteDocument({sid: this.sid, contentDocumentId: documentId});

            if (result.status !== STATUS_OPEN && !result.success) {
                this.redirectForStatus(result.status);
                return;
            }
            this.documents = result.documents || this.documents;
            if (!result.success) {
                this.uploadError = result.message;
            }
            this.saveConfirmed = false;
        } catch (error) {
            this.uploadError = reduceError(error);
        } finally {
            this.isUploading = false;
        }
    }

    /**
     * What Save & Finish Later and Save & Submit send to the server; see
     * ScholarshipEmergencyGrantLwcController.saveAnswers().
     *
     * @returns {{sid: string, answers: Object, expenses: string[], otherExpense: string, meetingDates: string[],
     *          signature: (string|undefined)}}
     *          The initials are only included when the scholarship has a completion statement.
     */
    buildSavePayload() {
        const answers = {};
        this.questions.forEach((question) => {
            answers[String(question.questionNumber)] = question.answer;
        });
        const payload = {
            sid: this.sid,
            answers,
            expenses: this.selectedExpenses,
            otherExpense: this.showOtherExpense ? this.otherExpense : null,
            meetingDates: this.meetingDates
        };
        if (this.hasCompletionStatement) {
            payload.signature = this.signature;
        }
        return payload;
    }

    /**
     * Counterpart of "Save & Submit" on Page 2. The application is checked here first and again on the server,
     * which then marks it complete and sends the confirmation email.
     */
    async handleSubmit() {
        if (this.isSaving) {
            return;
        }
        this.saveError = "";
        this.saveConfirmed = false;

        const datesValid = this.meetingDatesValid();
        const validation = validateForSubmit({
            questions: this.questions,
            expenseOptions: this.expenseOptions,
            selectedExpenses: this.selectedExpenses,
            otherExpense: this.otherExpense,
            completionStatementHtml: this.completionStatementHtml,
            signature: this.signature
        });
        this.submitErrors = validation.errors;
        if (!datesValid) {
            this.saveError = MEETING_DATES_INVALID_MESSAGE;
        }
        if (!validation.isValid || !datesValid) {
            return;
        }

        this.isSaving = true;
        let navigating = false;
        try {
            const result = await submitApplication(this.buildSavePayload());

            if (result.success) {
                if (result.submitEmailFailed) {
                    this.dispatchEvent(new ShowToastEvent({
                        title: "Confirmation email not sent",
                        message: "Your application was submitted, but the confirmation email could not be sent.",
                        variant: "warning",
                        mode: "sticky"
                    }));
                }
                this.navigateTo(this.completePageName, true);
                navigating = true;
                return;
            }

            if (result.status !== STATUS_OPEN) {
                navigating = this.redirectForStatus(result.status);
                if (navigating) {
                    return;
                }
            }
            // The server found something the browser check did not: show it on the fields it names.
            this.submitErrors = errorsFromInvalidFields(result.invalidFields);
            this.saveError = result.message;
        } catch (error) {
            this.saveError = reduceError(error);
        } finally {
            this.isSaving = navigating;
        }
    }

    async handleSaveFinishLater() {
        if (this.isSaving) {
            return;
        }
        this.saveError = "";
        this.saveConfirmed = false;

        const datesValid = this.meetingDatesValid();
        const validation = validateForSave({
            selectedExpenses: this.selectedExpenses,
            otherExpense: this.otherExpense
        });
        this.submitErrors = validation.errors;
        if (!datesValid) {
            this.saveError = MEETING_DATES_INVALID_MESSAGE;
        }
        if (!validation.isValid || !datesValid) {
            return;
        }
        this.isSaving = true;
        let navigating = false;
        try {
            const result = await saveAnswers(this.buildSavePayload());

            if (result.success) {
                this.saveConfirmed = true;
                this.dispatchEvent(new ShowToastEvent({
                    title: "Saved",
                    message: SAVED_MESSAGE,
                    variant: "success",
                    mode: "sticky"
                }));
                return;
            }

            if (result.status !== STATUS_OPEN) {
                navigating = this.redirectForStatus(result.status);
                if (navigating) {
                    return;
                }
            }
            this.saveError = result.message;
        } catch (error) {
            this.saveError = reduceError(error);
        } finally {
            this.isSaving = navigating;
        }
    }

    /**
     * Counterpart of GoCriteria() in the VF controller. Does not save, as in the VF page.
     */
    handlePreviousPage() {
        this.navigateTo(this.previousPageName, true);
    }

    handleGoHome() {
        this.navigateTo(this.homePageName, false);
    }

    /**
     * Counterpart of the PageReference returned by checkScholarshipAccess() in the VF flow.
     * Returns true when a navigation was started.
     */
    redirectForStatus(status) {
        if (status === STATUS_COMPLETE) {
            this.navigateTo(this.completePageName, true);
        } else if (status === STATUS_CLOSED || status === STATUS_NOT_YET_OPEN) {
            this.navigateTo(this.closedPageName, true);
        } else if (status === STATUS_CRITERIA_REQUIRED) {
            this.navigateTo(this.previousPageName, true);
        } else if (status === STATUS_NOT_EMERGENCY_GRANT) {
            this.navigateTo(this.standardPageName, true);
        } else {
            // Unknown scholarship: back to the scholarship list, as the VF page did.
            this.navigateTo(this.homePageName, false);
        }
        return true;
    }

    navigateTo(pageName, carrySid) {
        this[NavigationMixin.Navigate]({
            type: "comm__namedPage",
            attributes: {name: pageName},
            state: carrySid && this.sid ? {sid: this.sid} : {}
        }, true);
    }
}
