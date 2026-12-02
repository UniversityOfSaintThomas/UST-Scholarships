import {allowedExtensionsText, uploadHelpText} from "../documentHelpers";

describe("documentHelpers", () => {
    describe("allowedExtensionsText", () => {
        it("lists the extensions with 'or' before the last one", () => {
            expect(allowedExtensionsText([".pdf", ".doc", ".png"])).toBe(".pdf, .doc, or .png");
        });

        it("handles one extension and none", () => {
            expect(allowedExtensionsText([".pdf"])).toBe(".pdf");
            expect(allowedExtensionsText([])).toBe("");
            expect(allowedExtensionsText(undefined)).toBe("");
        });
    });

    describe("uploadHelpText", () => {
        it("says how many more documents can be uploaded and which types are accepted", () => {
            expect(uploadHelpText(3, 10, [".pdf", ".png"])).toBe(
                "You can upload 7 more documents (3 of 10 uploaded). Accepted file types: .pdf, or .png."
            );
        });

        it("uses the singular for the last document", () => {
            expect(uploadHelpText(9, 10, [".pdf"])).toContain("You can upload 1 more document (9 of 10 uploaded).");
        });

        it("says so when the maximum has been reached", () => {
            expect(uploadHelpText(10, 10, [".pdf"])).toBe(
                "You have uploaded the maximum of 10 documents. Remove one to upload another."
            );
        });
    });
});
