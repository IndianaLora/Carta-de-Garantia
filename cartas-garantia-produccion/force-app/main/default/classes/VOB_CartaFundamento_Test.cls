/**
 * Pruebas de VOB_CartaFundamento.
 * Funcionan con o sin la partición de Platform Cache en el org de pruebas.
 */
@IsTest
private class VOB_CartaFundamento_Test {

    @IsTest
    static void guardaYLeeDesdeLaCache() {
        String html = '<div>Primer párrafo</div><div>&#160;</div><div>Segundo párrafo</div>';

        Test.startTest();
        String llave = VOB_CartaFundamento.guardar(html);
        Test.setCurrentPage(Page.VOB_Carta_ExGratia_GT);
        if (llave != null) {
            ApexPages.currentPage().getParameters().put('decisionKey', llave);
            Assert.areEqual(html, new VOB_CartaFundamento().fundamento,
                            'La página debe leer el fundamento guardado en la caché');
        } else {
            // Sin partición de caché en este org: la llave es null y se usa la URL.
            ApexPages.currentPage().getParameters().put('decisionBasis', html);
            Assert.areEqual(html, new VOB_CartaFundamento().fundamento);
        }
        Test.stopTest();
    }

    @IsTest
    static void usaLaUrlSiNoHayLlave() {
        Test.setCurrentPage(Page.VOB_Carta_Negatoria_Gt);
        ApexPages.currentPage().getParameters().put('decisionBasis', '<div>Texto corto</div>');

        Assert.areEqual('<div>Texto corto</div>', new VOB_CartaFundamento().fundamento);
    }

    @IsTest
    static void llaveInvalidaOVencidaUsaLaUrl() {
        Test.setCurrentPage(Page.VOB_Carta_Negatoria_Gt);
        ApexPages.currentPage().getParameters().put('decisionKey', 'fnoexiste123');

        Assert.areEqual('', new VOB_CartaFundamento().fundamento,
                        'Sin valor en caché ni en la URL, la página muestra vacío');
    }

    @IsTest
    static void textoVacioNoSeGuarda() {
        Assert.isNull(VOB_CartaFundamento.guardar(''));
        Assert.isNull(VOB_CartaFundamento.guardar(null));
    }

    @IsTest
    static void accionDelFlowGuardaElFundamento() {
        VOB_CartaFundamento.Request r = new VOB_CartaFundamento.Request();
        r.fundamento = 'Primer párrafo\n\nSegundo párrafo con <etiqueta> & símbolos';

        Test.startTest();
        VOB_CartaFundamento.Response res =
            VOB_CartaFundamento.guardarDesdeFlow(new List<VOB_CartaFundamento.Request>{ r })[0];
        Test.stopTest();

        // Con partición: devuelve llave y existe. Sin partición en el org de pruebas: error claro.
        if (res.llaveFundamento != null) {
            Assert.isNull(res.mensajeDeError);
            Assert.isTrue(VOB_CartaFundamento.existe(res.llaveFundamento));
        } else {
            Assert.isNotNull(res.mensajeDeError);
        }
    }

    @IsTest
    static void accionDelFlowConTextoVacio() {
        VOB_CartaFundamento.Request r = new VOB_CartaFundamento.Request();
        r.fundamento = '';
        VOB_CartaFundamento.Response res =
            VOB_CartaFundamento.guardarDesdeFlow(new List<VOB_CartaFundamento.Request>{ r })[0];
        Assert.isNull(res.llaveFundamento);
        Assert.isNotNull(res.mensajeDeError);
    }

    @IsTest
    static void convierteTextoEnHtmlSeguro() {
        String html = VOB_CartaFundamento.aHtml('Línea <b>1</b>\n\nLínea 2');
        Assert.areEqual('<div>Línea &lt;b&gt;1&lt;/b&gt;</div><div>&#160;</div><div>Línea 2</div>', html);
        Assert.isFalse(VOB_CartaFundamento.existe(''));
        Assert.isFalse(VOB_CartaFundamento.existe('llave-invalida'));
    }
}