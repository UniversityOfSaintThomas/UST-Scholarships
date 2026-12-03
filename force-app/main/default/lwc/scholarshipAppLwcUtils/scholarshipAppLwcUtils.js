/**
 * Helpers shared by the scholarship LWCs. This bundle has no template: other components import from it with
 * `import {countWords} from "c/scholarshipAppLwcUtils"`. Kept free of any LWC imports so it can be unit tested.
 */

/**
 * Counts the words in a plain text by splitting on any whitespace (spaces, tabs and line breaks), ignoring
 * leading and trailing whitespace. Angle brackets are ordinary characters here, so use countHtmlWords for rich text.
 *
 * @param {string} text The plain text to count.
 * @returns {number} The number of words, 0 for empty or missing text.
 */
export function countWords(text) {
    if (text === null || text === undefined) {
        return 0;
    }
    const trimmed = String(text).trim();
    return trimmed === "" ? 0 : trimmed.split(/\s+/).length;
}

/**
 * Counts the words in rich text (HTML), as the essays and recommendations are. Closing block tags and line breaks
 * count as word separators, other tags (bold, links and so on) do not, so "<p>one</p><p>two</p>" is 2 words and
 * "<b>wo</b>rd" is 1. Non-breaking spaces count as spaces.
 *
 * @param {string} html The rich text to count.
 * @returns {number} The number of words, 0 for empty or missing text.
 */
export function countHtmlWords(html) {
    if (html === null || html === undefined) {
        return 0;
    }
    const text = String(html)
        .replace(/<\/(p|div|li|ul|ol|blockquote|pre|h[1-6])>|<br\s*\/?>/gi, " ")
        .replace(/<[^>]*>/g, "")
        .replace(/&nbsp;/gi, " ");
    return countWords(text);
}

/**
 * True when rich text contains something visible, so editor leftovers such as "<p><br></p>" count as empty.
 *
 * @param {string} html The rich text to check.
 * @returns {boolean} True when there is visible text or an image.
 */
export function hasText(html) {
    if (!html) {
        return false;
    }
    if (/<img/i.test(html)) {
        return true;
    }
    return html.replace(/<[^>]*>/g, "").replace(/&nbsp;/gi, " ").trim() !== "";
}

/**
 * The message to show for an error thrown by an Apex call or by the component itself.
 *
 * @param {Object} error The error caught from the call.
 * @returns {string} The server's message, else the error's own message, else a general one.
 */
export function reduceError(error) {
    if (error && error.body && error.body.message) {
        return error.body.message;
    }
    return (error && error.message) || "An unexpected error occurred. Please try again.";
}

const PAGE_TITLE_SUFFIX = "Scholarships at St. Thomas";

/**
 * Sets the browser tab title, for example "Spring Grant - Page 1 | Scholarships at St. Thomas". Blank parts are left
 * out, so a missing name gives "Closed | Scholarships at St. Thomas". Does nothing when both are blank, so the page's
 * default title (set in Experience Builder) stays.
 *
 * @param {string} scholarshipName The name of the scholarship, or blank.
 * @param {string} [pageLabel] Label for the page, such as "Page 1", or blank.
 */
export function setPageTitle(scholarshipName, pageLabel) {
    const parts = [scholarshipName, pageLabel].filter(Boolean);
    if (parts.length === 0) {
        return;
    }
    document.title = `${parts.join(" - ")} | ${PAGE_TITLE_SUFFIX}`;
}

/**
 * The classes for a help line under a field. The line turns red when the field has a problem, so the message that is
 * always on the page doubles as the error message.
 *
 * @param {*} hasError Truthy when the field has a problem to report.
 * @returns {string} The class attribute value.
 */
export function helpClass(hasError) {
    return hasError ? "slds-form-element__help slds-text-color_error" : "slds-form-element__help";
}
