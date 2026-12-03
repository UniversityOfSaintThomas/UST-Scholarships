import {countHtmlWords, countWords, hasText, helpClass, reduceError, setPageTitle} from "../scholarshipAppLwcUtils";

describe("helpClass", () => {
    it("is the plain help style when there is no problem", () => {
        expect(helpClass(undefined)).toBe("slds-form-element__help");
        expect(helpClass("")).toBe("slds-form-element__help");
    });

    it("adds the error colour when there is a problem", () => {
        expect(helpClass("This field is required.")).toBe("slds-form-element__help slds-text-color_error");
        expect(helpClass(true)).toBe("slds-form-element__help slds-text-color_error");
    });
});

describe("setPageTitle", () => {
    beforeEach(() => {
        document.title = "Default title";
    });

    it("sets the title from the scholarship name and page label", () => {
        setPageTitle("Spring Grant", "Page 1");
        expect(document.title).toBe("Spring Grant - Page 1 | Scholarships at St. Thomas");
    });

    it("leaves out whichever part is blank", () => {
        setPageTitle("Spring Grant");
        expect(document.title).toBe("Spring Grant | Scholarships at St. Thomas");
        setPageTitle("Spring Grant", "");
        expect(document.title).toBe("Spring Grant | Scholarships at St. Thomas");
        setPageTitle("", "Closed");
        expect(document.title).toBe("Closed | Scholarships at St. Thomas");
        setPageTitle(null, "Closed");
        expect(document.title).toBe("Closed | Scholarships at St. Thomas");
    });

    it("keeps the current title when both the name and the label are blank", () => {
        setPageTitle("", "");
        setPageTitle(null);
        setPageTitle(undefined, undefined);
        expect(document.title).toBe("Default title");
    });
});

describe("hasText", () => {
    it("is false for empty text and editor leftovers", () => {
        expect(hasText(null)).toBe(false);
        expect(hasText(undefined)).toBe(false);
        expect(hasText("")).toBe(false);
        expect(hasText("   ")).toBe(false);
        expect(hasText("<p><br></p>")).toBe(false);
        expect(hasText("<p>&nbsp;</p>")).toBe(false);
        expect(hasText("<p> </p><p>&nbsp;</p>")).toBe(false);
    });

    it("is true when there is visible text", () => {
        expect(hasText("<p>Hello</p>")).toBe(true);
        expect(hasText("plain text")).toBe(true);
        expect(hasText("<p><strong>x</strong></p>")).toBe(true);
    });

    it("is true for an image even without text", () => {
        expect(hasText('<p><img src="https://example.com/a.png"></p>')).toBe(true);
    });
});

describe("reduceError", () => {
    it("uses the message the server sent", () => {
        expect(reduceError({body: {message: "Server exploded"}, message: "Other"})).toBe("Server exploded");
    });

    it("uses the error's own message when there is no server message", () => {
        expect(reduceError({message: "Network down"})).toBe("Network down");
        expect(reduceError({body: {}, message: "Network down"})).toBe("Network down");
    });

    it("uses a general message when there is nothing to show", () => {
        const general = "An unexpected error occurred. Please try again.";
        expect(reduceError({})).toBe(general);
        expect(reduceError(null)).toBe(general);
        expect(reduceError(undefined)).toBe(general);
    });
});

describe("countWords", () => {
    it("returns 0 for empty, blank or missing text", () => {
        expect(countWords("")).toBe(0);
        expect(countWords("   ")).toBe(0);
        expect(countWords("\n\t ")).toBe(0);
        expect(countWords(null)).toBe(0);
        expect(countWords(undefined)).toBe(0);
    });

    it("counts words separated by single spaces", () => {
        expect(countWords("one")).toBe(1);
        expect(countWords("one two three")).toBe(3);
    });

    it("treats any run of whitespace as one separator", () => {
        expect(countWords("one   two")).toBe(2);
        expect(countWords("one\ntwo\r\nthree\tfour")).toBe(4);
    });

    it("ignores leading and trailing whitespace", () => {
        expect(countWords("  one two  ")).toBe(2);
        expect(countWords("\none two\n")).toBe(2);
    });

    it("counts angle brackets in plain text as ordinary characters", () => {
        expect(countWords("if a < b and c > d")).toBe(8);
    });
});

describe("countHtmlWords", () => {
    it("returns 0 for empty or missing text", () => {
        expect(countHtmlWords("")).toBe(0);
        expect(countHtmlWords(null)).toBe(0);
        expect(countHtmlWords(undefined)).toBe(0);
    });

    it("returns 0 for editor leftovers that have no visible text", () => {
        expect(countHtmlWords("<p><br></p>")).toBe(0);
        expect(countHtmlWords("<p>&nbsp;</p>")).toBe(0);
    });

    it("counts the words in one paragraph", () => {
        expect(countHtmlWords("<p>one two three</p>")).toBe(3);
    });

    it("counts words in separate paragraphs, lines and list items as separate", () => {
        expect(countHtmlWords("<p>one</p><p>two</p>")).toBe(2);
        expect(countHtmlWords("<p>one<br>two</p>")).toBe(2);
        expect(countHtmlWords("<ul><li>one</li><li>two</li></ul>")).toBe(2);
    });

    it("does not split a word at formatting tags", () => {
        expect(countHtmlWords("<p><b>wo</b>rd and <a href=\"https://example.com\">a link</a></p>")).toBe(4);
    });

    it("treats non-breaking spaces as spaces", () => {
        expect(countHtmlWords("<p>one&nbsp;two</p>")).toBe(2);
    });
});
