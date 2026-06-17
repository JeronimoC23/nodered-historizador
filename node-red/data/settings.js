/**
 * settings.js minimo para el stack LOCAL.
 *
 * Clave: credentialSecret = false  -> las credenciales (token de InfluxDB,
 * etc.) se guardan SIN encriptar en flows_cred.json, asi el proyecto es
 * portable y reproducible (no depende de una clave generada por instancia).
 * NO usar este modo en produccion.
 */
module.exports = {
    flowFile: 'flows.json',
    credentialSecret: false,

    uiPort: process.env.PORT || 1880,
    uiHost: "0.0.0.0",

    logging: {
        console: { level: "info", metrics: false, audit: false }
    },

    exportGlobalContextKeys: false,
    functionGlobalContext: {},

    editorTheme: {
        projects: { enabled: false },
        tours: false
    }
};
