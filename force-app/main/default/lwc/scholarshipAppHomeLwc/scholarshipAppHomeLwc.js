import {api, LightningElement, wire} from "lwc";
import {getRecord} from "lightning/uiRecordApi";
import USER_ID from "@salesforce/user/Id";
import FIRST_NAME from "@salesforce/schema/User.FirstName";
import LAST_NAME from "@salesforce/schema/User.LastName";

/**
 * LWC replacement for the ScholarshipHome VF page chrome: the "Scholarships" heading, the
 * "Scholarships for {first name} {last name}" line and the "Admissions Home" link, followed by the
 * eligible scholarship list. The list itself is the existing scholarshipEligibleListView component.
 */
export default class ScholarshipAppHomeLwc extends LightningElement {

    @api admissionsHomeLabel = "Admissions Home";

    // Admissions Home is the ApplicationPortal Visualforce page of the site, not an Experience Builder page, so it
    // is a plain URL and the link is followed normally.
    admissionsHomeUrl = "/Admissions/ApplicationPortal";
    firstName;
    lastName;

    @wire(getRecord, {recordId: USER_ID, fields: [FIRST_NAME, LAST_NAME]})
    wiredUser({data}) {
        if (data) {
            this.firstName = data.fields.FirstName ? data.fields.FirstName.value : undefined;
            this.lastName = data.fields.LastName ? data.fields.LastName.value : undefined;
        }
    }

    get fullName() {
        return [this.firstName, this.lastName].filter(Boolean).join(" ");
    }
}
