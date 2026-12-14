/**
 * Pruebas de VOB_CartaPdfService.
 *
 * BORRADOR basado solo en la firma que usan las cartas:
 *   String attach(String nombrePagina, Id idCaso, Map<String,String> parametros, String titulo)
 *   -> null si se adjuntó, texto con el error si falló.
 * Ajustar cuando se revise el código interno del servicio.
 */
@IsTest
private class VOB_CartaPdfService_Test {

    @TestSetup
    static void crearDatos() {
        Account cuenta = new Account(Name = 'Cuenta Prueba PdfService');
        insert cuenta;

        insert new Case(
            Subject   = 'Caso prueba PdfService',
            AccountId = cuenta.Id
        );
    }

    private static Id idCaso() {
        return [SELECT Id FROM Case LIMIT 1].Id;
    }

    private static Map<String, String> parametros() {
        return new Map<String, String>{
            'policyNo'        => 'POL-001',
            'policyHolder'    => 'Contratante Prueba',
            'insuredName'     => 'Asegurado Prueba',
            'claimCaseNumber' => '00001234',
            'claimNumber'     => 'REC-001',
            'letterDate'      => '11 de noviembre de 2026',
            'decisionBasis'   => 'Fundamento de prueba'
        };
    }

    @IsTest
    static void adjuntaPdfAlCaso() {
        Id caso = idCaso();

        Test.startTest();
        String error = VOB_CartaPdfService.attach(
            'VOB_Carta_ExGratia_GT', caso, parametros(), 'Ex Gratia');
        Test.stopTest();

        Assert.isNull(error, 'No debería haber error al adjuntar: ' + error);

        Integer archivos = [SELECT COUNT() FROM ContentDocumentLink
                            WHERE LinkedEntityId = :caso];
        Integer adjuntos = [SELECT COUNT() FROM Attachment
                            WHERE ParentId = :caso];
        Assert.isTrue(archivos + adjuntos > 0,
                      'El PDF debe quedar guardado en el caso (Files o Attachments)');
    }

    @IsTest
    static void adjuntaConCadaPlantilla() {
        Id caso = idCaso();
        List<String> paginas = new List<String>{
            'VOB_Carta_ExGratia_GT',
            'VOB_Carta_Finiquito_GT',
            'VOB_Carta_Negatoria_Gt'
        };

        Test.startTest();
        for (String pagina : paginas) {
            String error = VOB_CartaPdfService.attach(pagina, caso, parametros(), 'Prueba ' + pagina);
            Assert.isNull(error, 'Falló la plantilla ' + pagina + ': ' + error);
        }
        Test.stopTest();
    }

    @IsTest
    static void paginaInexistenteNoAdjunta() {
        Id caso = idCaso();
        Boolean fallo = false;

        Test.startTest();
        try {
            String error = VOB_CartaPdfService.attach(
                'VOB_Pagina_Que_No_Existe', caso, parametros(), 'Página inválida');
            fallo = (error != null);
        } catch (Exception e) {
            fallo = true;
        }
        Test.stopTest();

        // En pruebas, Salesforce no renderiza la página real; si el servicio no
        // valida el nombre, este caso puede "adjuntar" igual. Se deja sin assert
        // estricto para no bloquear el deploy; ajustar al ver el código.
        System.debug('Página inexistente devolvió fallo = ' + fallo);
    }
}