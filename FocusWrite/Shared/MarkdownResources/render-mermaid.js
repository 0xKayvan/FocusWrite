mermaid.initialize({
    startOnLoad: false,
    securityLevel: 'stricter',
    suppressErrorRendering: true,
    limits: { maxSourceLength: 32768, maxEdges: 500, maxNodes: 250 },
    secure: ['secure', 'securityLevel', 'startOnLoad', 'suppressErrorRendering', 'limits'],
});

async function focusWriteMermaid(source, dark) {
    const { svg } = await mermaid.render('focuswrite-diagram', source, {
        config: { theme: dark ? 'dark' : 'default' },
    });
    const root = new DOMParser().parseFromString(svg, 'image/svg+xml').documentElement;
    const viewBox = root.getAttribute('viewBox')?.trim().split(/[\s,]+/).map(Number);
    if (viewBox?.length !== 4 || !(viewBox[2] > 0) || !(viewBox[3] > 0)) throw new Error('Empty diagram');

    const [, , width, height] = viewBox;
    const scale = Math.min(2, 2048 / Math.max(width, height));
    root.setAttribute('width', width);
    root.setAttribute('height', height);
    const blob = new Blob([new XMLSerializer().serializeToString(root)], { type: 'image/svg+xml;charset=utf-8' });
    const url = URL.createObjectURL(blob);
    try {
        const image = new Image();
        await new Promise((resolve, reject) => {
            image.onload = resolve;
            image.onerror = reject;
            image.src = url;
        });
        const canvas = document.createElement('canvas');
        canvas.width = Math.max(1, Math.ceil(width * scale));
        canvas.height = Math.max(1, Math.ceil(height * scale));
        const context = canvas.getContext('2d');
        context.fillStyle = dark ? '#181818' : '#ffffff';
        context.fillRect(0, 0, canvas.width, canvas.height);
        context.drawImage(image, 0, 0, canvas.width, canvas.height);
        return canvas.toDataURL('image/png').split(',')[1];
    } finally {
        URL.revokeObjectURL(url);
    }
}
