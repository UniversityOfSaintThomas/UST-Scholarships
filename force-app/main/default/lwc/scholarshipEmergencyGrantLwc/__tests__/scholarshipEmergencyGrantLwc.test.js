import {createElement} from "lwc";
import ScholarshipEmergencyGrantLwc from "c/scholarshipEmergencyGrantLwc";
import {CurrentPageReference} from "lightning/navigation";
import getPageData from "@salesforce/apex/ScholarshipEmergencyGrantLwcController.getPageData";
import saveAnswers from "@salesforce/apex/ScholarshipEmergencyGrantLwcController.saveAnswers";
import submitApplication from "@salesforce/apex/ScholarshipEmergencyGrantLwcController.submitApplication";
import attachDocuments from "@salesforce/apex/ScholarshipEmergencyGrantLwcController.attachDocuments";
import deleteDocument from "@salesforce/apex/ScholarshipEmergencyGrantLwcController.deleteDocument";

// Replace the navigation stub with one that records Navigate calls. GenerateUrl serves the shared nav component.
jest.mock("lightning/navigation", () => {
    const Navigate = Symbol("Navigate");
    const GenerateUrl = Symbol("GenerateUrl");
    const mockNavigate = jest.fn();
    const NavigationMixin = (Base) => class extends Base {
        [Navigate](...args) {
            mockNavigate(...args);
        }

        [GenerateUrl]() {
            return Promise.resolve("#");
        }
    };
    NavigationMixin.Navigate = Navigate;
    NavigationMixin.GenerateUrl = GenerateUrl;
    const {createTestWireAdapter} = require("@salesforce/wire-service-jest-util");
    return {
        NavigationMixin,
        CurrentPageReference: createTestWireAdapter(jest.fn()),
        __mockNavigate: mockNavigate
    };
}, {virtual: true});

jest.mock("@salesforce/apex/ScholarshipEmergencyGrantLwcController.getPageData", () => ({default: jest.fn()}), {virtual: true});
jest.mock("@salesforce/apex/ScholarshipEmergencyGrantLwcController.saveAnswers", () => ({default: jest.fn()}), {virtual: true});
jest.mock("@salesforce/apex/ScholarshipEmergencyGrantLwcController.submitApplication", () => ({default: jest.fn()}), {virtual: true});
jest.mock("@salesforce/apex/ScholarshipEmergencyGrantLwcController.attachDocuments", () => ({default: jest.fn()}), {virtual: true});
jest.mock("@salesforce/apex/ScholarshipEmergencyGrantLwcController.deleteDocument", () => ({default: jest.fn()}), {virtual: true});

const {__mockNavigate: mockNavigate} = require("lightning/navigation");

const SID = "Scholarship-ABC";
const APPLICANT_ID = "a1Ehs000000EHgyEAG";

const question = (questionNumber, overrides = {}) => ({
    questionNumber,
    promptHtml: `<p>Question ${questionNumber}</p>`,
    answer: null,
    maxLength: 7000,
    ...overrides
});

const doc = (documentId, filename) => ({documentId, filename});

const openData = (overrides = {}) => ({
    status: "OPEN",
    scholarshipName: "Emergency Grant",
    applicantId: APPLICANT_ID,
    questions: [question(1), question(3)],
    expenseOptions: ["Groceries", "Utilities", "Other"],
    selectedExpenses: [],
    otherExpense: null,
    allowDocuments: false,
    maxDocuments: 10,
    allowedFileExtensions: [".pdf", ".png"],
    documents: [],
    completionStatementHtml: null,
    signature: null,
    ...overrides
});

// eslint-disable-next-line @lwc/lwc/no-async-operation
const flushPromises = () => new Promise((resolve) => setTimeout(resolve, 0));

async function mountWith(data, sid = SID) {
    getPageData.mockResolvedValue(data);
    const element = createElement("c-scholarship-emergency-grant-lwc", {is: ScholarshipEmergencyGrantLwc});
    document.body.appendChild(element);
    CurrentPageReference.emit({state: sid ? {sid} : {}});
    await flushPromises();
    return element;
}

const q = (element, selector) => element.shadowRoot.querySelector(selector);
const qAll = (element, selector) => Array.from(element.shadowRoot.querySelectorAll(selector));
// A help line under a field turns red when the field has a problem.
const isRed = (node) => node.classList.contains("slds-text-color_error");
const isRedById = (element, dataId) => isRed(q(element, `[data-id="${dataId}"]`));
const requiredHelps = (element) => qAll(element, '[data-id="question-required"]');


function typeAnswer(element, questionNumber, value) {
    q(element, `lightning-textarea[data-question="${questionNumber}"]`).dispatchEvent(new CustomEvent("change", {detail: {value}}));
}

async function checkExpenses(element, value) {
    q(element, 'lightning-checkbox-group[data-id="expenses-group"]').dispatchEvent(new CustomEvent("change", {detail: {value}}));
    await flushPromises();
}

async function typeOther(element, value) {
    q(element, 'lightning-input[data-id="other-expense"]').dispatchEvent(new CustomEvent("change", {detail: {value}}));
    await flushPromises();
}

async function pickMeetingDate(element, slot, value) {
    q(element, `lightning-input[data-id="meeting-date"][data-slot="${slot}"]`).dispatchEvent(new CustomEvent("change", {detail: {value}}));
    await flushPromises();
}

async function clickButton(element, id) {
    q(element, `lightning-button[data-id="${id}"]`).click();
    await flushPromises();
}

async function finishUpload(element, files) {
    q(element, 'lightning-file-upload[data-id="document-file-upload"]').dispatchEvent(new CustomEvent("uploadfinished", {detail: {files}}));
    await flushPromises();
}

describe("c-scholarship-emergency-grant-lwc", () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    describe("top navigation", () => {
        it("does not show the shared scholarship navigation", async () => {
            const element = await mountWith(openData());

            expect(q(element, "c-scholarship-app-nav-lwc")).toBeNull();
        });
    });

    describe("loading", () => {
        it("loads the scholarship for the sid in the URL and shows its name", async () => {
            const element = await mountWith(openData());

            expect(getPageData).toHaveBeenCalledWith({sid: SID});
            expect(q(element, '[data-id="heading"]').textContent).toBe("Emergency Grant");
            expect(mockNavigate).not.toHaveBeenCalled();
        });

        it("numbers the questions by their position on the page", async () => {
            const element = await mountWith(openData());

            const numbers = qAll(element, '[data-id="question-number"]').map((node) => node.textContent);

            expect(numbers).toEqual(["1.", "2."]);
        });

        it("asks which eligible expenses the applicant needs help with, next to its number", async () => {
            const element = await mountWith(openData());

            const prompt = q(element, '[data-id="expenses-prompt"]');
            expect(prompt.textContent).toContain("Which type of eligible expense are you requesting assistance with if your grant is approved? (Select all that apply)");
            expect(prompt.textContent).toContain("NON-ELIGIBLE EXPENSES: tuition and fees");
            const group = q(element, 'lightning-checkbox-group[data-id="expenses-group"]');
            expect(group.label).toContain("Which type of eligible expense");
            expect(group.variant).toBe("label-hidden");
        });

        it("continues the numbering through the expenses and documents sections", async () => {
            const element = await mountWith(openData({allowDocuments: true}));

            expect(q(element, '[data-id="expenses-number"]').textContent).toBe("3.");
            expect(q(element, '[data-id="documents-number"]').textContent).toBe("4.");
        });

        it("numbers the documents section next after the questions when there are no expense options", async () => {
            const element = await mountWith(openData({expenseOptions: [], allowDocuments: true}));

            expect(q(element, '[data-id="expenses-number"]')).toBeNull();
            expect(q(element, '[data-id="documents-number"]').textContent).toBe("3.");
        });

        it("renders only the questions the scholarship has", async () => {
            const element = await mountWith(openData());

            expect(qAll(element, '[data-id="question"]')).toHaveLength(2);
            expect(q(element, 'lightning-textarea[data-question="1"]')).not.toBeNull();
            expect(q(element, 'lightning-textarea[data-question="2"]')).toBeNull();
            expect(q(element, 'lightning-textarea[data-question="3"]')).not.toBeNull();
        });

        it("renders questions 5 to 8 like any other question", async () => {
            const element = await mountWith(openData({questions: [question(5), question(8)]}));

            expect(q(element, 'lightning-textarea[data-question="5"]')).not.toBeNull();
            expect(q(element, 'lightning-textarea[data-question="8"]')).not.toBeNull();
        });

        it("shows the word count of a saved answer", async () => {
            const element = await mountWith(openData({questions: [question(1, {answer: "one two three"})]}));

            expect(q(element, '[data-id="word-count"]').textContent).toBe("Word count: 3");
        });

        it("hides the questions section when there are none", async () => {
            const element = await mountWith(openData({questions: []}));

            expect(qAll(element, '[data-id="question"]')).toHaveLength(0);
            expect(q(element, 'lightning-checkbox-group[data-id="expenses-group"]')).not.toBeNull();
        });

        it("explains instead of redirecting when there is no sid in the URL (e.g. Experience Builder)", async () => {
            const element = await mountWith(openData(), null);

            expect(getPageData).not.toHaveBeenCalled();
            expect(mockNavigate).not.toHaveBeenCalled();
            expect(q(element, '[data-id="missing-sid"]')).not.toBeNull();
        });

        it("shows the error when the page cannot be loaded", async () => {
            getPageData.mockRejectedValue({body: {message: "Boom"}});
            const element = createElement("c-scholarship-emergency-grant-lwc", {is: ScholarshipEmergencyGrantLwc});
            document.body.appendChild(element);
            CurrentPageReference.emit({state: {sid: SID}});
            await flushPromises();

            expect(q(element, '[data-id="load-error"]').textContent).toContain("Boom");
        });
    });

    describe("redirects (sanity check)", () => {
        it.each([
            ["COMPLETE", "Scholarship_Application_Complete_Lwc__c", {sid: SID}],
            ["CLOSED", "Scholarship_Closed_Lwc__c", {sid: SID}],
            ["NOT_YET_OPEN", "Scholarship_Closed_Lwc__c", {sid: SID}],
            ["CRITERIA_REQUIRED", "Scholarship_Application_Page_Lwc_1__c", {sid: SID}],
            ["NOT_EMERGENCY_GRANT", "Scholarship_Application_Page_Lwc_2__c", {sid: SID}],
            ["NOT_FOUND", "Scholarship_Home_Lwc__c", {}]
        ])("navigates away when the status is %s", async (status, pageName, state) => {
            await mountWith({status, questions: []});

            expect(mockNavigate).toHaveBeenCalledWith(
                {type: "comm__namedPage", attributes: {name: pageName}, state},
                true
            );
        });
    });

    describe("eligible expenses", () => {
        it("offers the expenses returned by the server as checkboxes and shows the saved ones as checked", async () => {
            const element = await mountWith(openData({selectedExpenses: ["Utilities"]}));

            const group = q(element, 'lightning-checkbox-group[data-id="expenses-group"]');
            expect(group.options).toEqual([
                {label: "Groceries", value: "Groceries"},
                {label: "Utilities", value: "Utilities"},
                {label: "Other", value: "Other"}
            ]);
            expect(group.value).toEqual(["Utilities"]);
        });

        it("hides the expenses section when there are no options", async () => {
            const element = await mountWith(openData({expenseOptions: []}));

            expect(q(element, 'lightning-checkbox-group[data-id="expenses-group"]')).toBeNull();
        });

        it("shows the text field only while Other is checked", async () => {
            const element = await mountWith(openData());
            expect(q(element, 'lightning-input[data-id="other-expense"]')).toBeNull();

            await checkExpenses(element, ["Groceries", "Other"]);
            expect(q(element, 'lightning-input[data-id="other-expense"]')).not.toBeNull();

            await checkExpenses(element, ["Groceries"]);
            expect(q(element, 'lightning-input[data-id="other-expense"]')).toBeNull();
        });

        it("shows the saved Other text", async () => {
            const element = await mountWith(openData({selectedExpenses: ["Other"], otherExpense: "Car seat"}));

            expect(q(element, 'lightning-input[data-id="other-expense"]').value).toBe("Car seat");
        });

        it("forgets the Other text when Other is unchecked", async () => {
            saveAnswers.mockResolvedValue({success: true, status: "OPEN"});
            const element = await mountWith(openData({selectedExpenses: ["Other"], otherExpense: "Car seat"}));

            await checkExpenses(element, []);
            await checkExpenses(element, ["Other"]);

            expect(q(element, 'lightning-input[data-id="other-expense"]').value).toBe("");
        });
    });

    describe("documents", () => {
        it("explains what to upload, notes it is not anonymous and links to the Dean of Students email", async () => {
            const element = await mountWith(openData({allowDocuments: true}));

            expect(q(element, '[data-id="document-prompt"]').textContent).toContain("Please upload all documents or screenshots (up to 10 files)");
            expect(q(element, '[data-id="non-anonymous"]').textContent).toContain("(Non-anonymous question)");
            expect(q(element, '[data-id="non-anonymous-help"]').content)
                .toBe("Your name and file upload actions will be recorded and visible to the Dean of Students");
            expect(q(element, '[data-id="dean-email"]').getAttribute("href")).toBe("mailto:deansstudents@stthomas.edu");
        });

        it("is not shown when the scholarship does not allow documents", async () => {
            const element = await mountWith(openData({allowDocuments: false}));

            expect(q(element, '[data-id="documents"]')).toBeNull();
            expect(q(element, 'lightning-file-upload')).toBeNull();
        });

        it("lets the applicant pick several files for their own application record, limited to the allowed types", async () => {
            const element = await mountWith(openData({allowDocuments: true}));

            const upload = q(element, 'lightning-file-upload[data-id="document-file-upload"]');
            expect(upload.recordId).toBe(APPLICANT_ID);
            expect(upload.accept).toEqual([".pdf", ".png"]);
            expect(upload.multiple).toBe(true);
            expect(upload.label).toContain("You can upload 10 more documents");
            expect(upload.disabled).toBe(false);
        });

        it("lists the documents already uploaded", async () => {
            const element = await mountWith(openData({allowDocuments: true, documents: [doc("069A", "Lease.pdf"), doc("069B", "Bill.png")]}));

            expect(qAll(element, '[data-id="document-name"]').map((node) => node.textContent)).toEqual(["Lease.pdf", "Bill.png"]);
            expect(q(element, 'lightning-file-upload[data-id="document-file-upload"]').label).toContain("You can upload 8 more documents");
        });

        it("disables the upload once the maximum is reached", async () => {
            const documents = Array.from({length: 10}, (_, index) => doc(`069${index}`, `File ${index}.pdf`));
            const element = await mountWith(openData({allowDocuments: true, documents}));

            expect(q(element, 'lightning-file-upload[data-id="document-file-upload"]').disabled).toBe(true);
            expect(q(element, 'lightning-file-upload[data-id="document-file-upload"]').label).toContain("maximum of 10 documents");
        });

        it("confirms the uploaded files with the server and shows the documents it returns", async () => {
            attachDocuments.mockResolvedValue({success: true, status: "OPEN", documents: [doc("069A", "Lease.pdf"), doc("069B", "Bill.png")]});
            const element = await mountWith(openData({allowDocuments: true}));

            await finishUpload(element, [{documentId: "069A", name: "Lease.pdf"}, {documentId: "069B", name: "Bill.png"}]);

            expect(attachDocuments).toHaveBeenCalledWith({sid: SID, contentDocumentIds: ["069A", "069B"]});
            expect(qAll(element, '[data-id="document-name"]')).toHaveLength(2);
            expect(q(element, '[data-id="document-error"]')).toBeNull();
        });

        it("shows why files were rejected and still shows the documents that were kept", async () => {
            attachDocuments.mockResolvedValue({
                success: false,
                status: "OPEN",
                message: "You can upload up to 10 documents. Remove one to add another.",
                documents: [doc("069A", "Lease.pdf")]
            });
            const element = await mountWith(openData({allowDocuments: true}));

            await finishUpload(element, [{documentId: "069A"}, {documentId: "069B"}]);

            expect(q(element, '[data-id="document-error"]').textContent).toContain("up to 10 documents");
            expect(qAll(element, '[data-id="document-name"]')).toHaveLength(1);
        });

        it("shows an error when the server call fails", async () => {
            attachDocuments.mockRejectedValue({body: {message: "Upload failed"}});
            const element = await mountWith(openData({allowDocuments: true}));

            await finishUpload(element, [{documentId: "069A"}]);

            expect(q(element, '[data-id="document-error"]').textContent).toContain("Upload failed");
        });

        it("ignores an upload event without files", async () => {
            const element = await mountWith(openData({allowDocuments: true}));

            await finishUpload(element, []);

            expect(attachDocuments).not.toHaveBeenCalled();
        });

        it("redirects when the server says the application is no longer open", async () => {
            attachDocuments.mockResolvedValue({success: false, status: "CLOSED", message: "Closed"});
            const element = await mountWith(openData({allowDocuments: true}));

            await finishUpload(element, [{documentId: "069A"}]);

            expect(mockNavigate).toHaveBeenCalledWith(
                {type: "comm__namedPage", attributes: {name: "Scholarship_Closed_Lwc__c"}, state: {sid: SID}},
                true
            );
        });

        it("removes a document", async () => {
            deleteDocument.mockResolvedValue({success: true, status: "OPEN", documents: [doc("069B", "Bill.png")]});
            const element = await mountWith(openData({allowDocuments: true, documents: [doc("069A", "Lease.pdf"), doc("069B", "Bill.png")]}));

            await clickButton(element, "document-delete");

            expect(deleteDocument).toHaveBeenCalledWith({sid: SID, contentDocumentId: "069A"});
            expect(qAll(element, '[data-id="document-name"]').map((node) => node.textContent)).toEqual(["Bill.png"]);
        });

        it("shows why a document could not be removed", async () => {
            deleteDocument.mockResolvedValue({success: false, status: "OPEN", message: "Could not delete", documents: [doc("069A", "Lease.pdf")]});
            const element = await mountWith(openData({allowDocuments: true, documents: [doc("069A", "Lease.pdf")]}));

            await clickButton(element, "document-delete");

            expect(q(element, '[data-id="document-error"]').textContent).toContain("Could not delete");
            expect(qAll(element, '[data-id="document-name"]')).toHaveLength(1);
        });
    });

    describe("meeting dates", () => {
        it("asks for three dates and times in Central Time, numbered after the documents", async () => {
            const element = await mountWith(openData({allowDocuments: true}));

            expect(q(element, '[data-id="meeting-dates-prompt"]').textContent).toContain("All times are in Central Time.");
            expect(q(element, '[data-id="meeting-dates-number"]').textContent).toBe("5.");
            const pickers = qAll(element, 'lightning-input[data-id="meeting-date"]');
            expect(pickers.map((picker) => picker.label)).toEqual(["Date and Time 1", "Date and Time 2", "Date and Time 3"]);
            expect(qAll(element, '[data-id="meeting-date-number"]').map((node) => node.textContent)).toEqual(["1.", "2.", "3."]);
            pickers.forEach((picker) => {
                expect(picker.type).toBe("datetime");
                expect(picker.timezone).toBe("America/Chicago");
                expect(picker.variant).toBe("label-hidden");
            });
        });

        it("numbers the section right after the expenses when documents are not allowed", async () => {
            const element = await mountWith(openData({allowDocuments: false}));

            expect(q(element, '[data-id="meeting-dates-number"]').textContent).toBe("4.");
        });

        it("fills the pickers with the saved dates", async () => {
            const element = await mountWith(openData({meetingDates: ["2026-12-15T16:00:00.000Z"]}));

            const values = qAll(element, 'lightning-input[data-id="meeting-date"]').map((picker) => picker.value);
            expect(values).toEqual(["2026-12-15T16:00:00.000Z", null, null]);
        });

        it("sends the picked dates on save and treats a cleared picker as empty", async () => {
            saveAnswers.mockResolvedValue({success: true, status: "OPEN"});
            const element = await mountWith(openData({meetingDates: ["2026-12-15T16:00:00.000Z"]}));

            await pickMeetingDate(element, 3, "2026-12-17T20:30:00.000Z");
            await pickMeetingDate(element, 1, "");
            await clickButton(element, "save-finish-later");

            expect(saveAnswers.mock.calls[0][0].meetingDates).toEqual([null, null, "2026-12-17T20:30:00.000Z"]);
        });
    });

    describe("Save & Finish Later", () => {
        it("sends the answers, the checked expenses and the Other text", async () => {
            saveAnswers.mockResolvedValue({success: true, status: "OPEN"});
            const element = await mountWith(openData());
            typeAnswer(element, 1, "First answer");
            await checkExpenses(element, ["Groceries", "Other"]);
            await typeOther(element, "Car seat");

            await clickButton(element, "save-finish-later");

            expect(saveAnswers).toHaveBeenCalledWith({
                sid: SID,
                answers: {1: "First answer", 3: null},
                expenses: ["Groceries", "Other"],
                otherExpense: "Car seat",
                meetingDates: [null, null, null]
            });
            expect(q(element, '[data-id="save-confirmation"]')).not.toBeNull();
        });

        it("does not send the Other text while Other is not checked", async () => {
            saveAnswers.mockResolvedValue({success: true, status: "OPEN"});
            const element = await mountWith(openData({selectedExpenses: ["Groceries"]}));

            await clickButton(element, "save-finish-later");

            expect(saveAnswers.mock.calls[0][0].otherExpense).toBeNull();
        });

        it("sends the initials only when the scholarship has a completion statement", async () => {
            saveAnswers.mockResolvedValue({success: true, status: "OPEN"});
            const without = await mountWith(openData());
            await clickButton(without, "save-finish-later");
            expect(saveAnswers.mock.calls[0][0]).not.toHaveProperty("signature");
            document.body.removeChild(without);

            const withStatement = await mountWith(openData({completionStatementHtml: "<p>I agree</p>", signature: "AB"}));
            await clickButton(withStatement, "save-finish-later");
            expect(saveAnswers.mock.calls[1][0].signature).toBe("AB");
        });

        it("shows the message when the save fails", async () => {
            saveAnswers.mockResolvedValue({success: false, status: "OPEN", message: "Scholarship not saved"});
            const element = await mountWith(openData());

            await clickButton(element, "save-finish-later");

            expect(q(element, '[data-id="save-error"]').textContent).toContain("Scholarship not saved");
            expect(q(element, '[data-id="save-confirmation"]')).toBeNull();
        });

        it("redirects when the application is no longer open", async () => {
            saveAnswers.mockResolvedValue({success: false, status: "COMPLETE", message: "Not available"});
            const element = await mountWith(openData());

            await clickButton(element, "save-finish-later");

            expect(mockNavigate).toHaveBeenCalledWith(
                {type: "comm__namedPage", attributes: {name: "Scholarship_Application_Complete_Lwc__c"}, state: {sid: SID}},
                true
            );
        });
    });

    describe("Save & Submit", () => {
        const fillIn = async (element) => {
            typeAnswer(element, 1, "First answer");
            typeAnswer(element, 3, "Third answer");
            await checkExpenses(element, ["Groceries"]);
        };

        it("blocks an incomplete application and shows what is missing without calling the server", async () => {
            const element = await mountWith(openData());

            await clickButton(element, "save-submit");

            expect(submitApplication).not.toHaveBeenCalled();
            expect(requiredHelps(element).filter(isRed)).toHaveLength(2);
            expect(isRedById(element, "expenses-required")).toBe(true);
            expect(q(element, '[data-id="expenses-required"]').textContent).toBe("Select at least one expense.");
            expect(q(element, '[data-id="submit-summary"]')).not.toBeNull();
        });

        it("asks for the Other text when Other is checked without it", async () => {
            const element = await mountWith(openData());
            await fillIn(element);
            await checkExpenses(element, ["Other"]);

            await clickButton(element, "save-submit");

            expect(submitApplication).not.toHaveBeenCalled();
            expect(isRedById(element, "other-expense-required")).toBe(true);
            expect(q(element, '[data-id="other-expense-required"]').textContent).toBe("Please describe the other expense.");
        });

        it("asks for the initials when there is a completion statement", async () => {
            const element = await mountWith(openData({completionStatementHtml: "<p>I agree</p>"}));
            await fillIn(element);

            await clickButton(element, "save-submit");

            expect(submitApplication).not.toHaveBeenCalled();
            expect(isRedById(element, "signature-required")).toBe(true);
        });

        it("clears an error once the field is fixed", async () => {
            const element = await mountWith(openData());
            await clickButton(element, "save-submit");
            expect(isRedById(element, "expenses-required")).toBe(true);

            await checkExpenses(element, ["Groceries"]);

            expect(isRedById(element, "expenses-required")).toBe(false);
        });

        it("submits a complete application and goes to the Complete page", async () => {
            submitApplication.mockResolvedValue({success: true, status: "OPEN", submitEmailFailed: false});
            const element = await mountWith(openData());
            await fillIn(element);

            await clickButton(element, "save-submit");

            expect(submitApplication).toHaveBeenCalledWith({
                sid: SID,
                answers: {1: "First answer", 3: "Third answer"},
                expenses: ["Groceries"],
                otherExpense: null,
                meetingDates: [null, null, null]
            });
            expect(mockNavigate).toHaveBeenCalledWith(
                {type: "comm__namedPage", attributes: {name: "Scholarship_Application_Complete_Lwc__c"}, state: {sid: SID}},
                true
            );
        });

        it("warns when the application was submitted but the confirmation email failed", async () => {
            submitApplication.mockResolvedValue({success: true, status: "OPEN", submitEmailFailed: true});
            const element = await mountWith(openData());
            const toastHandler = jest.fn();
            element.addEventListener("lightning__showtoast", toastHandler);
            await fillIn(element);

            await clickButton(element, "save-submit");

            expect(toastHandler).toHaveBeenCalledTimes(1);
            expect(toastHandler.mock.calls[0][0].detail.title).toBe("Confirmation email not sent");
            expect(mockNavigate).toHaveBeenCalled();
        });

        it("shows the fields the server found incomplete", async () => {
            submitApplication.mockResolvedValue({
                success: false,
                status: "OPEN",
                message: "Please select at least one expense.",
                invalidFields: ["expenses"]
            });
            const element = await mountWith(openData());
            await fillIn(element);

            await clickButton(element, "save-submit");

            expect(isRedById(element, "expenses-required")).toBe(true);
            expect(q(element, '[data-id="save-error"]').textContent).toContain("at least one expense");
            expect(mockNavigate).not.toHaveBeenCalled();
        });
    });

    describe("Previous Page", () => {
        it("goes back to Page 1 with the sid and does not save", async () => {
            const element = await mountWith(openData());

            await clickButton(element, "previous-page");

            expect(saveAnswers).not.toHaveBeenCalled();
            expect(mockNavigate).toHaveBeenCalledWith(
                {type: "comm__namedPage", attributes: {name: "Scholarship_Application_Page_Lwc_1__c"}, state: {sid: SID}},
                true
            );
        });
    });
});
