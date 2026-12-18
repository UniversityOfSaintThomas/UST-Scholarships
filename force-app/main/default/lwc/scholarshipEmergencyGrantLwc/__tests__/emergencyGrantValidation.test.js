import {
    errorsFromInvalidFields,
    EXPENSES_MESSAGE,
    OTHER_EXPENSE_MESSAGE,
    REQUIRED_MESSAGE,
    validateForSubmit
} from "../emergencyGrantValidation";

const complete = (overrides = {}) => ({
    questions: [{questionNumber: 1, answer: "An answer"}, {questionNumber: 3, answer: "Another"}],
    selectedExpenses: ["Groceries"],
    otherExpense: "",
    completionStatementHtml: "",
    signature: "",
    ...overrides
});

describe("emergencyGrantValidation", () => {
    describe("validateForSubmit", () => {
        it("accepts a complete application", () => {
            expect(validateForSubmit(complete())).toEqual({isValid: true, errors: {}});
        });

        it("requires every question to be answered", () => {
            const result = validateForSubmit(complete({
                questions: [{questionNumber: 1, answer: "  "}, {questionNumber: 3, answer: null}, {questionNumber: 4, answer: "Fine"}]
            }));

            expect(result.isValid).toBe(false);
            expect(result.errors).toEqual({"question:1": REQUIRED_MESSAGE, "question:3": REQUIRED_MESSAGE});
        });

        it("accepts an application with no questions", () => {
            expect(validateForSubmit(complete({questions: []})).isValid).toBe(true);
            expect(validateForSubmit(complete({questions: undefined})).isValid).toBe(true);
        });

        it("requires at least one expense", () => {
            expect(validateForSubmit(complete({selectedExpenses: []})).errors).toEqual({expenses: EXPENSES_MESSAGE});
            expect(validateForSubmit(complete({selectedExpenses: undefined})).errors).toEqual({expenses: EXPENSES_MESSAGE});
        });

        it("does not require an expense when the scholarship offers none", () => {
            expect(validateForSubmit(complete({expenseOptions: [], selectedExpenses: []}))).toEqual({isValid: true, errors: {}});
            expect(validateForSubmit(complete({expenseOptions: ["Groceries"], selectedExpenses: []})).errors)
                .toEqual({expenses: EXPENSES_MESSAGE});
        });

        it("requires text when Other is checked", () => {
            const missing = validateForSubmit(complete({selectedExpenses: ["Groceries", "Other"], otherExpense: "   "}));
            const given = validateForSubmit(complete({selectedExpenses: ["Groceries", "Other"], otherExpense: "Car seat"}));

            expect(missing.errors).toEqual({expensesOther: OTHER_EXPENSE_MESSAGE});
            expect(given.isValid).toBe(true);
        });

        it("ignores text typed for Other when Other is not checked", () => {
            expect(validateForSubmit(complete({otherExpense: ""})).isValid).toBe(true);
        });

        it("requires initials only when there is a completion statement", () => {
            expect(validateForSubmit(complete({completionStatementHtml: "<p>Agree</p>", signature: " "})).errors)
                .toEqual({signature: REQUIRED_MESSAGE});
            expect(validateForSubmit(complete({completionStatementHtml: "<p>Agree</p>", signature: "AB"})).isValid).toBe(true);
            expect(validateForSubmit(complete({signature: ""})).isValid).toBe(true);
        });

        it("reports every problem at once", () => {
            const result = validateForSubmit(complete({
                questions: [{questionNumber: 1, answer: ""}],
                selectedExpenses: [],
                completionStatementHtml: "<p>Agree</p>"
            }));

            expect(Object.keys(result.errors).sort()).toEqual(["expenses", "question:1", "signature"]);
        });
    });

    describe("errorsFromInvalidFields", () => {
        it("gives each field name returned by the server a message", () => {
            expect(errorsFromInvalidFields(["question:2", "expenses", "expensesOther", "signature"])).toEqual({
                "question:2": REQUIRED_MESSAGE,
                expenses: EXPENSES_MESSAGE,
                expensesOther: OTHER_EXPENSE_MESSAGE,
                signature: REQUIRED_MESSAGE
            });
        });

        it("returns no errors for no fields", () => {
            expect(errorsFromInvalidFields(undefined)).toEqual({});
            expect(errorsFromInvalidFields([])).toEqual({});
        });
    });
});
