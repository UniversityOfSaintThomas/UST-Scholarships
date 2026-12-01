import {api, LightningElement} from "lwc";
import {NavigationMixin} from "lightning/navigation";
import IS_GUEST from "@salesforce/user/isGuest";

/**
 * The "Scholarships" heading with the Scholarship List, Admissions Home and Login links shown at the top of the
 * scholarship application pages (LWC replacement for the nav block of the Scholarship VF pages). Login is only
 * shown to guests. No Apex: the links are plain Experience Builder named pages.
 */
export default class ScholarshipAppNavLwc extends NavigationMixin(LightningElement) {

    // Experience Builder page API names. "Login" is the site's standard login page.
    @api scholarshipListPageName = "Scholarship_Home_Lwc__c";
    @api loginPageName = "Login";
    // Admissions Home is the ApplicationPortal Visualforce page of the site, not an Experience Builder page, so it
    // is a plain URL and the link is followed normally.
    @api admissionsHomeUrl = "/Admissions/ApplicationPortal";

    // Link targets. "#" is the fallback until the URLs are generated; the click handler still navigates.
    scholarshipListUrl = "#";
    loginUrl = "#";
    isGuest = IS_GUEST;

    connectedCallback() {
        this.generateLinkUrl(this.scholarshipListPageName, (url) => {
            this.scholarshipListUrl = url;
        });
        if (this.isGuest) {
            this.generateLinkUrl(this.loginPageName, (url) => {
                this.loginUrl = url;
            });
        }
    }

    generateLinkUrl(pageName, setUrl) {
        this[NavigationMixin.GenerateUrl](this.namedPageReference(pageName))
            .then(setUrl)
            .catch(() => {
                // Keep the "#" fallback.
            });
    }

    namedPageReference(pageName) {
        return {type: "comm__namedPage", attributes: {name: pageName}, state: {}};
    }

    handleNavClick(event) {
        event.preventDefault();
        this[NavigationMixin.Navigate](this.namedPageReference(event.currentTarget.dataset.page));
    }
}
