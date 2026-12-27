// shared message color picker

/**
 * @brief applies a message color or restores the theme default
 *
 * @param string color -> hex color or an empty string for the default
 *
 * @return void
 */
function chat_color__apply(color)
{
    g_selected_font_color = color || "#ffffff";
    document.getElementById("chat-input-container-text-input").style.color = color;
    document.getElementById("color-picker-selector-div").style.backgroundColor = color;
}

/**
 * @brief places the palette beside its button and keeps it inside the viewport
 *
 * @return void
 */
function chat_color__position()
{
    const panel = document.getElementById("chat-color-menu");
    if (!panel.showPopover || !panel.matches(":popover-open"))
    {
        return;
    }
    const button = document.getElementById("color-picker-selector-div").getBoundingClientRect();
    const composer = document.getElementById("chat-input-file-input-container").getBoundingClientRect();
    if (!button.width)
    {
        panel.hidePopover();
        return;
    }

    const viewport = window.visualViewport;
    const left = viewport?.offsetLeft || 0;
    const top = viewport?.offsetTop || 0;
    const right = left + (viewport?.width || window.innerWidth);
    const bottom = top + (viewport?.height || window.innerHeight);
    const scale = panel.getBoundingClientRect().width / panel.offsetWidth;
    panel.style.maxHeight = Math.max(0, bottom - top - 16) / scale + "px";
    const bounds = panel.getBoundingClientRect();
    const x = Math.max(left + 8, Math.min(button.left - 10, right - bounds.width - 8));

    // leave the draft visible
    let y = composer.top - bounds.height - 8;
    if (y < top + 8)
    {
        y = button.top - bounds.height - 8;
    }
    if (y < top + 8 && button.bottom + bounds.height + 16 <= bottom)
    {
        y = button.bottom + 8;
    }
    panel.style.left = x / scale + "px";
    panel.style.top = Math.max(top + 8, Math.min(y, bottom - bounds.height - 8)) / scale + "px";
}

/**
 * @brief sets up the message color picker and preview
 *
 * @return void
 */
function chat_color__setup()
{
    const panel = document.getElementById("chat-color-menu");
    const button = document.getElementById("color-picker-selector-div");
    const field = document.getElementById("color-picker-input");
    const hue = document.getElementById("chat-color-hue");
    const area = document.getElementById("chat-color-area");
    const apply = document.getElementById("chat-color-apply");
    let saturation = 0;
    let value = 1;

    // synchronize preview and marker
    function preview(hex)
    {
        field.value = hex.toUpperCase();
        apply.disabled = false;
        panel.style.setProperty("--chat-color", hex);
        area.style.setProperty("--hue", hue.value);
        area.style.setProperty("--x", saturation * 100 + "%");
        area.style.setProperty("--y", (1 - value) * 100 + "%");
    }

    // convert RGB to HSV
    function read_hex(hex)
    {
        const [r, g, b] = hex.slice(1).match(/../g).map(pair => parseInt(pair, 16) / 255);
        value = Math.max(r, g, b);
        const delta = value - Math.min(r, g, b);
        saturation = value ? delta / value : 0;
        if (delta)
        {
            const sector = value === r ? (g - b) / delta : value === g ? 2 + (b - r) / delta : 4 + (r - g) / delta;
            hue.value = Math.round(sector * 60 + 360) % 360;
        }
        preview(hex);
    }

    // convert HSV to RGB
    function update_color()
    {
        const rgb = [5, 3, 1].map(offset =>
        {
            const phase = (offset + hue.valueAsNumber / 60) % 6;
            const channel = value * (1 - saturation * Math.max(0, Math.min(phase, 4 - phase, 1)));
            return Math.round(channel * 255).toString(16).padStart(2, "0");
        });
        preview("#" + rgb.join(""));
    }

    function pick(event)
    {
        const box = area.getBoundingClientRect();
        saturation = Math.min(1, Math.max(0, (event.clientX - box.left) / box.width));
        value = 1 - Math.min(1, Math.max(0, (event.clientY - box.top) / box.height));
        update_color();
    }

    area.onpointerdown = function(event)
    {
        if (event.button === 0)
        {
            area.setPointerCapture(event.pointerId);
            pick(event);
        }
    };
    area.onpointermove = function(event)
    {
        if (area.hasPointerCapture(event.pointerId))
        {
            pick(event);
        }
    };
    hue.oninput = update_color;
    field.oninput = function()
    {
        const hex = field.value.replace(/^#/, "");
        apply.disabled = !/^[0-9a-f]{6}$/i.test(hex);
        if (!apply.disabled)
        {
            read_hex("#" + hex);
        }
    };
    field.onfocus = () => field.select();
    field.onkeydown = function(event)
    {
        if (event.key === "Enter")
        {
            event.preventDefault();
            apply.click();
        }
    };

    function read_current_color()
    {
        const theme_color = getComputedStyle(document.getElementById("chat-input-container-text-input")).color;
        const rgb = theme_color.match(/^rgb\((\d+), (\d+), (\d+)\)$/);
        const initial = rgb ? "#" + rgb.slice(1).map(n => Number(n).toString(16).padStart(2, "0")).join("") : "#ffffff";
        read_hex(button.style.backgroundColor ? g_selected_font_color : initial);
    }

    apply.onclick = () => chat_color__apply(field.value.toLowerCase());
    panel.addEventListener("beforetoggle", function(event)
    {
        if (event.newState === "open")
        {
            panel.scrollTop = 0;
            read_current_color();
            requestAnimationFrame(chat_color__position);
        }
    });
    window.addEventListener("resize", chat_color__position);
    window.visualViewport?.addEventListener("resize", chat_color__position);
    window.visualViewport?.addEventListener("scroll", chat_color__position);
}
