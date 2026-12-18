/**
 * The completeness rules for Save & Submit on the Emergency Grant page, checked in the browser before anything is
 * sent. ScholarshipEmergencyGrantLwcController.validateForSubmit() applies the same rules on the server, which is
 * the authoritative check. Kept free of any LWC imports so it can be unit tested.
 *
 * Errors are returned as an object keyed the same way the server names fields:
 * "question:1", "expenses", "expensesOther" and "signature".
 */

// The expense value that asks for free text. Same value as the picklist on Scholarship__c.
export const OTHER_EXPENSE = "Other";

export const REQUIRED_MESSAGE = "This field is required.";
export const EXPENSES_MESSAGE = "Please select at least one expense.";
export const OTHER_EXPENSE_MESSAGE = "Please describe the other expense.";

function isBlank(value) {
    return value === null || value === undefined || String(value).trim() === "";
}

/**
 * @param {{questions: Array, expenseOptions: string[], selectedExpenses: string[], otherExpense: string, completionStatementHtml: string, signature: string}} application
 *        What the applicant has on the page. When expenseOptions is given and empty, the expense question is not
 *        shown, so no expense is required.
 * @returns {{isValid: boolean, errors: Object<string, string>}} The first problem found for each field.
 */
export function validateForSubmit({questions, expenseOptions, selectedExpenses, otherExpense, completionStatementHtml, signature}) {
    const errors = {};

    // Every configured question needs an answer.
    (questions || []).forEach((question) => {
        if (isBlank(question.answer)) {
            errors[`question:${question.questionNumber}`] = REQUIRED_MESSAGE;
        }
    });

    // At least one expense when the scholarship offers any, and "Other" needs its text. Documents are optional.
    const expensesAsked = !Array.isArray(expenseOptions) || expenseOptions.length > 0;
    const selected = selectedExpenses || [];
    if (expensesAsked && selected.length === 0) {
        errors.expenses = EXPENSES_MESSAGE;
    } else if (selected.includes(OTHER_EXPENSE) && isBlank(otherExpense)) {
        errors.expensesOther = OTHER_EXPENSE_MESSAGE;
    }

    // The initials are only asked for when the scholarship has a completion statement.
    if (!isBlank(completionStatementHtml) && isBlank(signature)) {
        errors.signature = REQUIRED_MESSAGE;
    }

    return {isValid: Object.keys(errors).length === 0, errors};
}

/**
 * The one rule Save & Finish Later enforces: when "Other" is checked, its text is needed.
 *
 * @param {{selectedExpenses: string[], otherExpense: string}} application What the applicant has on the page.
 * @returns {{isValid: boolean, errors: Object<string, string>}} Keyed like validateForSubmit().
 */
export function validateForSave({selectedExpenses, otherExpense}) {
    const errors = {};
    if ((selectedExpenses || []).includes(OTHER_EXPENSE) && isBlank(otherExpense)) {
        errors.expensesOther = OTHER_EXPENSE_MESSAGE;
    }
    return {isValid: Object.keys(errors).length === 0, errors};
}

/**
 * Turns the field names the server returns for an incomplete application into messages for the page.
 *
 * @param {string[]} invalidFields Field names such as "question:1" or "expenses".
 * @returns {Object<string, string>} The same keys with a message each.
 */
export function errorsFromInvalidFields(invalidFields) {
    const errors = {};
    (invalidFields || []).forEach((field) => {
        if (field === "expenses") {
            errors[field] = EXPENSES_MESSAGE;
        } else if (field === "expensesOther") {
            errors[field] = OTHER_EXPENSE_MESSAGE;
        } else {
            errors[field] = REQUIRED_MESSAGE;
        }
    });
    return errors;
}
