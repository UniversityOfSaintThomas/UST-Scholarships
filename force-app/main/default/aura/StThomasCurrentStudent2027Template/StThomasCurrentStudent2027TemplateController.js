({
    doInit: function(component, event, helper) {
        // Set current year
        var currentYear = new Date().getFullYear().toString();
        component.set("v.currentYear", currentYear);

        // Inject the theme CSS <link> tags directly (ltng:require stopped applying
        // styles on published Experience Cloud sites after the Winter '27 update).
        helper.loadStyles(component);
    },

    toggleSearch: function(component, event, helper) {
        var searchOpen = component.get("v.searchOpen");
        component.set("v.searchOpen", !searchOpen);

        // Toggle body class for search state
        var body = document.querySelector('body');
        if (body) {
            if (!searchOpen) {
                body.setAttribute('data-search-active', '');
            } else {
                body.removeAttribute('data-search-active');
            }
        }
    },

    toggleMenu: function(component, event, helper) {
        var menuOpen = component.get("v.menuOpen");
        component.set("v.menuOpen", !menuOpen);

        // Close search if open when opening menu
        if (!menuOpen) {
            component.set("v.searchOpen", false);
        }

        // Toggle body scroll lock
        var body = document.querySelector('body');
        if (body) {
            if (!menuOpen) {
                body.style.overflow = 'hidden';
            } else {
                body.style.overflow = '';
            }
        }
    }
})