import {createElement} from "lwc";
import ScholarshipAppNavLwc from "c/scholarshipAppNavLwc";

// Replace the navigation stub with one that records Navigate calls and returns a URL built from the page name.
jest.mock("lightning/navigation", () => {
    const Navigate = Symbol("Navigate");
    const GenerateUrl = Symbol("GenerateUrl");
    const mockNavigate = jest.fn();
    const mockGenerateUrl = jest.fn((pageReference) => Promise.resolve(`/Admissions/s/${pageReference.attributes.name}`));
    const NavigationMixin = (Base) => class extends Base {
        [Navigate](...args) {
            mockNavigate(...args);
        }

        [GenerateUrl](...args) {
            return mockGenerateUrl(...args);
        }
    };
    NavigationMixin.Navigate = Navigate;
    NavigationMixin.GenerateUrl = GenerateUrl;
    return {NavigationMixin, __mockNavigate: mockNavigate, __mockGenerateUrl: mockGenerateUrl};
}, {virtual: true});

// The running user is a signed-in user here. The guest case is in scholarshipAppNavLwc.guest.test.js.
jest.mock("@salesforce/user/isGuest", () => ({__esModule: true, default: false}), {virtual: true});

const {__mockNavigate: mockNavigate, __mockGenerateUrl: mockGenerateUrl} = require("lightning/navigation");

// eslint-disable-next-line @lwc/lwc/no-async-operation
const flushPromises = () => new Promise((resolve) => setTimeout(resolve, 0));

const q = (element, selector) => element.shadowRoot.querySelector(selector);

async function mount(props = {}) {
    const element = createElement("c-scholarship-app-nav-lwc", {is: ScholarshipAppNavLwc});
    Object.assign(element, props);
    document.body.appendChild(element);
    await flushPromises();
    return element;
}

describe("c-scholarship-app-nav-lwc", () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    it("shows the Scholarships heading with links to the scholarship list and Admissions Home", async () => {
        const element = await mount();

        expect(q(element, '[data-id="nav"] h1').textContent).toBe("Scholarships");
        expect(q(element, '[data-id="nav-scholarship-list"]').textContent).toBe("Scholarship List");
        expect(q(element, '[data-id="nav-scholarship-list"]').getAttribute("href")).toBe("/Admissions/s/Scholarship_Home_Lwc__c");
        expect(q(element, '[data-id="nav-admissions-home"]').textContent).toBe("Admissions Home");
        expect(q(element, '[data-id="nav-admissions-home"]').getAttribute("href")).toBe("/Admissions/ApplicationPortal");
    });

    it("hides the Login link from signed-in users", async () => {
        const element = await mount();

        expect(q(element, '[data-id="nav-login"]')).toBeNull();
        expect(mockGenerateUrl).toHaveBeenCalledTimes(1);
    });

    it("uses the page name and URL it is given", async () => {
        const element = await mount({scholarshipListPageName: "My_List__c", admissionsHomeUrl: "/Other/Portal"});

        expect(q(element, '[data-id="nav-scholarship-list"]').getAttribute("href")).toBe("/Admissions/s/My_List__c");
        expect(q(element, '[data-id="nav-admissions-home"]').getAttribute("href")).toBe("/Other/Portal");
    });

    it("navigates to the scholarship list page when its link is clicked", async () => {
        const element = await mount();

        q(element, '[data-id="nav-scholarship-list"]').click();

        expect(mockNavigate).toHaveBeenCalledWith({type: "comm__namedPage", attributes: {name: "Scholarship_Home_Lwc__c"}, state: {}});
    });

    it("leaves the Admissions Home link to the browser instead of navigating in the site", async () => {
        const element = await mount();

        q(element, '[data-id="nav-admissions-home"]').click();

        expect(mockNavigate).not.toHaveBeenCalled();
    });

    it("keeps working with a '#' link when the URL cannot be generated", async () => {
        mockGenerateUrl.mockRejectedValue(new Error("no url"));
        const element = await mount();

        expect(q(element, '[data-id="nav-scholarship-list"]').getAttribute("href")).toBe("#");
        q(element, '[data-id="nav-scholarship-list"]').click();
        expect(mockNavigate).toHaveBeenCalledWith({type: "comm__namedPage", attributes: {name: "Scholarship_Home_Lwc__c"}, state: {}});
    });
});
