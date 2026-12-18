({
    loadStyles: function(component) {
        // Inject the theme stylesheet <link> tags into the document head.
        // $Resource URLs are resolved in the component markup and passed in via
        // attributes, because $Resource cannot be resolved from plain JavaScript.
        var styles = [
            component.get("v.templateCssUrl"),
            component.get("v.sldsTokensCssUrl")
        ];

        styles.forEach(function(href) {
            if (!href) {
                return;
            }
            // Avoid injecting the same stylesheet twice.
            if (document.querySelector('link[data-stthomas-theme="true"][href="' + href + '"]')) {
                return;
            }
            var link = document.createElement('link');
            link.rel = 'stylesheet';
            link.type = 'text/css';
            link.href = href;
            link.setAttribute('data-stthomas-theme', 'true');
            document.head.appendChild(link);
        });

        console.log('Theme styles injected:', styles.join(', '));
    }
})