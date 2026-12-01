import {createElement} from "lwc";
import ScholarshipAppHomeLwc from "c/scholarshipAppHomeLwc";
import {getRecord} from "lightning/uiRecordApi";

// eslint-disable-next-line @lwc/lwc/no-async-operation
const flushPromises = () => new Promise((resolve) => setTimeout(resolve, 0));

const q = (element, selector) => element.shadowRoot.querySelector(selector);

function mount(props = {}) {
    const element = createElement("c-scholarship-app-home-lwc", {is: ScholarshipAppHomeLwc});
    Object.assign(element, props);
    document.body.appendChild(element);
    return element;
}

describe("c-scholarship-app-home-lwc", () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    it("shows the Scholarships heading and embeds the eligible scholarship list", async () => {
        const element = mount();
        await flushPromises();

        expect(q(element, '[data-id="heading"]').textContent).toBe("Scholarships");
        expect(q(element, "c-scholarship-eligible-list-view")).not.toBeNull();
    });

    it("shows 'Scholarships for' the user's first and last name", async () => {
        const element = mount();
        getRecord.emit({fields: {FirstName: {value: "Ada"}, LastName: {value: "Lovelace"}}});
        await flushPromises();

        expect(q(element, '[data-id="user-line"]').textContent).toBe("Scholarships for Ada Lovelace");
    });

    it("hides the user line until the name is known", async () => {
        const element = mount();
        await flushPromises();

        expect(q(element, '[data-id="user-line"]')).toBeNull();
    });

    it("uses only the part of the name that exists", async () => {
        const element = mount();
        getRecord.emit({fields: {FirstName: {value: null}, LastName: {value: "Lovelace"}}});
        await flushPromises();

        expect(q(element, '[data-id="user-line"]').textContent).toBe("Scholarships for Lovelace");
    });

    it("links Admissions Home to the ApplicationPortal page with the configured text", async () => {
        const element = mount({admissionsHomeLabel: "Back to Admissions"});
        await flushPromises();

        const link = q(element, '[data-id="admissions-home"]');
        expect(link.textContent).toBe("Back to Admissions");
        expect(link.getAttribute("href")).toBe("/Admissions/ApplicationPortal");
    });

    it("defaults the Admissions Home link text", async () => {
        const element = mount();
        await flushPromises();

        expect(q(element, '[data-id="admissions-home"]').textContent).toBe("Admissions Home");
    });

    it("leaves the Admissions Home link to the browser instead of navigating in the site", async () => {
        const element = mount();
        await flushPromises();

        const event = new CustomEvent("click", {cancelable: true});
        q(element, '[data-id="admissions-home"]').dispatchEvent(event);

        expect(event.defaultPrevented).toBe(false);
    });
});
