import {createElement} from "lwc";
import ScholarshipAppNavLwc from "c/scholarshipAppNavLwc";

// The navigation for a guest user. The signed-in cases are in scholarshipAppNavLwc.test.js.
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
    return {NavigationMixin, __mockNavigate: mockNavigate};
}, {virtual: true});

jest.mock("@salesforce/user/isGuest", () => ({__esModule: true, default: true}), {virtual: true});

const {__mockNavigate: mockNavigate} = require("lightning/navigation");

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

describe("c-scholarship-app-nav-lwc as a guest", () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    it("shows the Login link", async () => {
        const element = await mount();

        expect(q(element, '[data-id="nav-login"]').textContent).toBe("Login");
        expect(q(element, '[data-id="nav-login"]').getAttribute("href")).toBe("/Admissions/s/Login");
    });

    it("navigates to the Login page when Login is clicked", async () => {
        const element = await mount({loginPageName: "Login"});

        q(element, '[data-id="nav-login"]').click();

        expect(mockNavigate).toHaveBeenCalledWith({type: "comm__namedPage", attributes: {name: "Login"}, state: {}});
    });
});
