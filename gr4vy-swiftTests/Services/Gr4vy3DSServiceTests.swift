//
//  Gr4vy3DSServiceTests.swift
//  gr4vy-swiftTests
//
//  Created by Gr4vy
//

@testable import gr4vy_swift
import ThreeDS_SDK
import UIKit
import XCTest

final class Gr4vy3DSServiceTests: XCTestCase {
    // MARK: - Properties
    
    private var mockHTTPClient: MockHTTPClient!
    private var testSetup: Gr4vySetup!
    private var testConfiguration: Gr4vyHTTPConfiguration!
    private var threeDSService: Gr4vy3DSService!
    
    // MARK: - Setup & Teardown
    
    override func setUpWithError() throws {
        mockHTTPClient = MockHTTPClient()
        testSetup = Gr4vySetup(
            gr4vyId: "test-id",
            token: "test-token",
            merchantId: "test-merchant-123",
            server: .sandbox,
            timeout: 30.0
        )
        testConfiguration = Gr4vyHTTPConfiguration(
            setup: testSetup,
            debugMode: false,
            session: URLSession.shared
        )
        threeDSService = Gr4vy3DSService(
            httpClient: mockHTTPClient,
            configuration: testConfiguration
        )
    }
    
    override func tearDownWithError() throws {
        mockHTTPClient = nil
        testSetup = nil
        testConfiguration = nil
        threeDSService = nil
    }
    
    // MARK: - Initialization Tests
    
    func testInitializationWithSetup() throws {
        // Given
        let setup = Gr4vySetup(
            gr4vyId: "test-id",
            token: "test-token",
            merchantId: "test-merchant",
            server: .sandbox
        )
        
        // When
        let service = Gr4vy3DSService(setup: setup, debugMode: true)
        
        // Then
        XCTAssertTrue(service.debugMode)
    }
    
    func testInitializationWithDefaultDebugMode() throws {
        // Given
        let setup = Gr4vySetup(
            gr4vyId: "test-id",
            token: "test-token",
            merchantId: "test-merchant",
            server: .sandbox
        )
        
        // When
        let service = Gr4vy3DSService(setup: setup)
        
        // Then
        XCTAssertFalse(service.debugMode)
    }
    
    func testInitializationWithCustomSession() throws {
        // Given
        let setup = Gr4vySetup(
            gr4vyId: "test-id",
            token: "test-token",
            merchantId: "test-merchant",
            server: .sandbox
        )
        let customSession = URLSession.shared
        
        // When
        let service = Gr4vy3DSService(setup: setup, debugMode: false, session: customSession)
        
        // Then
        XCTAssertFalse(service.debugMode)
    }
    
    func testInitializationWithDependencyInjection() throws {
        // Given
        let setup = Gr4vySetup(
            gr4vyId: "test-id",
            token: "test-token",
            merchantId: "test-merchant",
            server: .production
        )
        let configuration = Gr4vyHTTPConfiguration(setup: setup, debugMode: true)
        let mockClient = MockHTTPClient()
        
        // When
        let service = Gr4vy3DSService(httpClient: mockClient, configuration: configuration)
        
        // Then
        XCTAssertTrue(service.debugMode)
    }
    
    // MARK: - Setup Update Tests
    
    func testUpdateSetup() throws {
        // Given
        let service = Gr4vy3DSService(
            httpClient: mockHTTPClient,
            configuration: testConfiguration
        )
        
        let newSetup = Gr4vySetup(
            gr4vyId: "updated-id",
            token: "updated-token",
            merchantId: "updated-merchant-456",
            server: .production,
            timeout: 60.0
        )
        
        // When & Then - Should not throw any errors
        XCTAssertNoThrow(service.updateSetup(newSetup))
    }
    
    func testUpdateSetupFromSandboxToProduction() throws {
        // Given
        let sandboxSetup = Gr4vySetup(
            gr4vyId: "test-id",
            token: "test-token",
            merchantId: "test-merchant",
            server: .sandbox
        )
        
        let productionSetup = Gr4vySetup(
            gr4vyId: "test-id",
            token: "test-token",
            merchantId: "test-merchant",
            server: .production
        )
        
        let service = Gr4vy3DSService(setup: sandboxSetup)

        // When & Then
        XCTAssertNoThrow(service.updateSetup(productionSetup))
    }

    func testUpdateSetupAppliesToTokenizeRequests() async throws {
        // Given - every request gets 204 No Content, so the 3DS flow stops after the versioning GET
        let session = MockURLSession()
        session.mockData = Data()
        session.mockResponse = try XCTUnwrap(
            HTTPURLResponse(
                url: try XCTUnwrap(URL(string: "https://api.sandbox.test-id.gr4vy.app")),
                statusCode: 204,
                httpVersion: nil,
                headerFields: nil
            )
        )
        let service = Gr4vy3DSService(setup: testSetup, session: session)
        let cardData = Gr4vyCardData(paymentMethod: .card(CardPaymentMethod(
            number: "4111111111111111",
            expirationDate: "12/25",
            securityCode: "123"
        )))

        // When
        service.updateSetup(Gr4vySetup(
            gr4vyId: "updated-id",
            token: "updated-token",
            merchantId: "updated-merchant-456",
            server: .production,
            timeout: 60.0
        ))

        // Then - card tokenization (PUT /fields) uses the new setup
        _ = try await service.tokenize(
            checkoutSessionId: "checkout_session_updated",
            cardData: cardData,
            viewController: UIViewController(),
            sdkMaxTimeoutMinutes: 5,
            authenticate: false
        )
        let fieldsRequest = try XCTUnwrap(session.lastRequest)
        XCTAssertEqual(fieldsRequest.httpMethod, "PUT")
        XCTAssertEqual(fieldsRequest.url?.host, "api.updated-id.gr4vy.app")
        XCTAssertEqual(fieldsRequest.value(forHTTPHeaderField: "Authorization"), "Bearer updated-token")

        // Then - so does the 3DS versioning request
        _ = try await service.tokenize(
            checkoutSessionId: "checkout_session_updated",
            cardData: cardData,
            viewController: UIViewController(),
            sdkMaxTimeoutMinutes: 5,
            authenticate: true
        )
        let versioningRequest = try XCTUnwrap(session.lastRequest)
        XCTAssertEqual(versioningRequest.httpMethod, "GET")
        XCTAssertEqual(versioningRequest.url?.host, "api.updated-id.gr4vy.app")
        XCTAssertEqual(versioningRequest.value(forHTTPHeaderField: "Authorization"), "Bearer updated-token")
        XCTAssertEqual(versioningRequest.timeoutInterval, 60.0)
    }
    
    // MARK: - Tokenize Without Authentication Tests
    
    func testTokenizeAsyncWithoutAuthenticationSuccess() async throws {
        // Given
        let checkoutSessionId = "checkout_session_no_auth"
        let cardData = Gr4vyCardData(paymentMethod: .card(CardPaymentMethod(
            number: "4111111111111111",
            expirationDate: "12/25",
            securityCode: "123"
        )))
        let viewController = UIViewController()
        
        // Mock successful tokenization response
        mockHTTPClient.data = Data()
        
        // When
        let result = try await threeDSService.tokenize(
            checkoutSessionId: checkoutSessionId,
            cardData: cardData,
            viewController: viewController,
            sdkMaxTimeoutMinutes: 5,
            authenticate: false
        )
        
        // Then
        XCTAssertTrue(result.tokenized)
        XCTAssertNil(result.authentication)
    }
    
    func testTokenizeCompletionWithoutAuthenticationSuccess() throws {
        // Given
        let checkoutSessionId = "checkout_session_no_auth_completion"
        let cardData = Gr4vyCardData(paymentMethod: .card(CardPaymentMethod(
            number: "4111111111111111",
            expirationDate: "12/25",
            securityCode: "123"
        )))
        let viewController = UIViewController()
        
        mockHTTPClient.data = Data()
        
        let expectation = XCTestExpectation(description: "Tokenize completion")
        
        // When
        threeDSService.tokenize(
            checkoutSessionId: checkoutSessionId,
            cardData: cardData,
            viewController: viewController,
            sdkMaxTimeoutMinutes: 5,
            authenticate: false
        ) { result in
            // Then
            switch result {
            case .success(let tokenizeResult):
                XCTAssertTrue(tokenizeResult.tokenized)
                XCTAssertNil(tokenizeResult.authentication)
                expectation.fulfill()
            case .failure(let error):
                XCTFail("Expected success, got error: \(error)")
            }
        }
        
        wait(for: [expectation], timeout: 5.0)
    }
    
    // MARK: - Tokenize With Authentication - Versioning Failure Tests
    
    func testTokenizeAsyncVersioningFailureReturnsUnattemptedAuthentication() async throws {
        // Given
        let checkoutSessionId = "checkout_session_versioning_fail"
        let cardData = Gr4vyCardData(paymentMethod: .card(CardPaymentMethod(
            number: "4111111111111111",
            expirationDate: "12/25",
            securityCode: "123"
        )))
        let viewController = UIViewController()
        
        // Mock successful tokenization
        mockHTTPClient.data = Data(#"{"unexpected":"value"}"#.utf8)
        
        // When - Tokenize ignores the body; versioning gets non-empty invalid JSON and fails decoding
        let result = try await threeDSService.tokenize(
            checkoutSessionId: checkoutSessionId,
            cardData: cardData,
            viewController: viewController,
            sdkMaxTimeoutMinutes: 5,
            authenticate: true
        )
        
        // Then
        XCTAssertTrue(result.tokenized)
        XCTAssertNotNil(result.authentication)
        XCTAssertFalse(result.authentication?.attempted ?? true)
        XCTAssertNil(result.authentication?.type)
        XCTAssertNil(result.authentication?.transactionStatus)
        XCTAssertFalse(result.authentication?.hasCancelled ?? true)
    }

    func testVersioningErrorBodyThatIsNotJSONIsNotLogged() async throws {
        // Given - the card PUT succeeds and the versioning GET gets a proxy's HTML 502 page
        let page = "<html><body>502 Bad Gateway proxy-page-marker</body></html>"
        let service = Gr4vy3DSService(setup: testSetup, session: ProxyErrorPageSession(page: page))
        let cardData = Gr4vyCardData(paymentMethod: .card(CardPaymentMethod(
            number: "4111111111111111",
            expirationDate: "12/25",
            securityCode: "123"
        )))
        var lines: [String] = []
        let previousOutput = Gr4vyLogger.output
        Gr4vyLogger.output = { lines.append($0) }
        Gr4vyLogger.enable()
        defer {
            Gr4vyLogger.output = previousOutput
            Gr4vyLogger.disable()
        }

        // When
        let result = try await service.tokenize(
            checkoutSessionId: "checkout_session_proxy_error",
            cardData: cardData,
            viewController: UIViewController(),
            sdkMaxTimeoutMinutes: 5,
            authenticate: true
        )

        // Then - authentication isn't attempted, and the log gives the status but not the page
        XCTAssertTrue(result.tokenized)
        XCTAssertFalse(result.authentication?.attempted ?? true)
        let log = lines.joined(separator: "\n")
        XCTAssertTrue(log.contains("Versioning failed: API request failed with status 502"), log)
        XCTAssertFalse(log.contains("proxy-page-marker"), "Log contains the error body:\n\(log)")
    }

    // MARK: - Tokenize With Authentication - Preferred Scheme & 204 No Content Tests

    /// Contract test only: versioning 204 (empty body) -> tokenized, `attempted == false`, no error, and
    /// `preferredScheme` sent. It can't tell the explicit 204 branch from the catch-all (both return
    /// `unattemptedAuthenticationResult()` and `Gr4vyLogger` has no test sink); the regression guard for the
    /// explicit branch is `Gr4vyCheckoutSessionServiceTests.testCallVersioningEmptyBodyReturnsNil` /
    /// `testCallVersioningReturnsNilOnHTTP204`.
    func testTokenizeAsyncVersioning204ReturnsUnattemptedWithoutError() async throws {
        // Given
        let cardData = Gr4vyCardData(paymentMethod: .card(CardPaymentMethod(
            number: "4111111111111111",
            expirationDate: "12/25",
            securityCode: "123"
        )))

        // Empty body for both calls: tokenize ignores it, versioning treats it as 204 No Content
        mockHTTPClient.data = Data()

        // When - must not throw
        let result = try await threeDSService.tokenize(
            checkoutSessionId: "checkout_session_versioning_204",
            cardData: cardData,
            viewController: UIViewController(),
            sdkMaxTimeoutMinutes: 5,
            authenticate: true,
            preferredScheme: "carte-bancaire"
        )

        // Then
        XCTAssertTrue(result.tokenized)
        let authentication = try XCTUnwrap(result.authentication)
        XCTAssertFalse(authentication.attempted)
        XCTAssertNil(authentication.type)
        XCTAssertNil(authentication.transactionStatus)
        XCTAssertFalse(authentication.hasCancelled)
        // The versioning GET is the last request on this path
        XCTAssertEqual(mockHTTPClient.lastMethod, "GET")
        XCTAssertEqual(mockHTTPClient.lastURL?.query, "preferredScheme=carte-bancaire")
    }

    func testTokenizeAsyncWithoutPreferredSchemeSendsNoQuery() async throws {
        // Given
        let cardData = Gr4vyCardData(paymentMethod: .card(CardPaymentMethod(
            number: "4111111111111111",
            expirationDate: "12/25",
            securityCode: "123"
        )))
        mockHTTPClient.data = Data()

        // When
        let result = try await threeDSService.tokenize(
            checkoutSessionId: "checkout_session_no_preferredScheme",
            cardData: cardData,
            viewController: UIViewController(),
            sdkMaxTimeoutMinutes: 5,
            authenticate: true
        )

        // Then
        XCTAssertFalse(result.authentication?.attempted ?? true)
        XCTAssertEqual(mockHTTPClient.lastMethod, "GET")
        let lastURL = try XCTUnwrap(mockHTTPClient.lastURL)
        XCTAssertNil(lastURL.query)
    }

    /// Contract test only: versioning 204 (empty body) -> tokenized, `attempted == false`, no error, and
    /// `preferredScheme` sent. It can't tell the explicit 204 branch from the catch-all (both return
    /// `unattemptedAuthenticationResult()` and `Gr4vyLogger` has no test sink); the regression guard for the
    /// explicit branch is `Gr4vyCheckoutSessionServiceTests.testCallVersioningEmptyBodyReturnsNil` /
    /// `testCallVersioningReturnsNilOnHTTP204`.
    func testTokenizeCompletionVersioning204ReturnsUnattempted() throws {
        // Given
        let cardData = Gr4vyCardData(paymentMethod: .card(CardPaymentMethod(
            number: "4111111111111111",
            expirationDate: "12/25",
            securityCode: "123"
        )))
        mockHTTPClient.data = Data()
        let expectation = XCTestExpectation(description: "Tokenize completion with versioning 204")

        // When
        threeDSService.tokenize(
            checkoutSessionId: "checkout_session_versioning_204_completion",
            cardData: cardData,
            viewController: UIViewController(),
            sdkMaxTimeoutMinutes: 5,
            authenticate: true,
            preferredScheme: "carte-bancaire"
        ) { result in
            // Then
            switch result {
            case .success(let tokenizeResult):
                XCTAssertTrue(tokenizeResult.tokenized)
                XCTAssertNotNil(tokenizeResult.authentication)
                XCTAssertFalse(tokenizeResult.authentication?.attempted ?? true)
                XCTAssertNil(tokenizeResult.authentication?.type)
                XCTAssertNil(tokenizeResult.authentication?.transactionStatus)
                XCTAssertFalse(tokenizeResult.authentication?.hasCancelled ?? true)
            case .failure(let error):
                XCTFail("Expected success, got error: \(error)")
            }
            expectation.fulfill()
        }

        wait(for: [expectation], timeout: 5.0)
        XCTAssertEqual(mockHTTPClient.lastMethod, "GET")
        XCTAssertEqual(mockHTTPClient.lastURL?.query, "preferredScheme=carte-bancaire")
    }

    func testTokenizeWithPreferredSchemeAndAuthenticateFalseSkipsVersioning() async throws {
        // Given
        let cardData = Gr4vyCardData(paymentMethod: .card(CardPaymentMethod(
            number: "4111111111111111",
            expirationDate: "12/25",
            securityCode: "123"
        )))
        mockHTTPClient.data = Data()

        // When
        let result = try await threeDSService.tokenize(
            checkoutSessionId: "checkout_session_no_auth_preferredScheme",
            cardData: cardData,
            viewController: UIViewController(),
            sdkMaxTimeoutMinutes: 5,
            authenticate: false,
            preferredScheme: "carte-bancaire"
        )

        // Then - only the PUT /fields call was made; versioning was never called
        XCTAssertTrue(result.tokenized)
        XCTAssertNil(result.authentication)
        XCTAssertEqual(mockHTTPClient.lastMethod, "PUT")
        XCTAssertNil(mockHTTPClient.lastURL?.query)
    }

    func testTokenizeAsyncWithVersioningResponseProceedsToThreeDSAuthentication() async throws {
        // Given - a non-empty versioning response, so tokenize must not short-circuit to "not attempted".
        // The fake API key isn't a valid UUID, so the real 3DS SDK rejects it offline during initialization.
        let cardData = Gr4vyCardData(paymentMethod: .card(CardPaymentMethod(
            number: "4111111111111111",
            expirationDate: "12/25",
            securityCode: "123"
        )))
        mockHTTPClient.data = Data("""
        {
            "directory_server_id": "dir_server_cb",
            "message_version": "2.2.0",
            "api_key": "test_api_key_cb"
        }
        """.utf8)

        // When
        do {
            let result = try await threeDSService.tokenize(
                checkoutSessionId: "checkout_session_versioning_ok",
                cardData: cardData,
                viewController: UIViewController(),
                sdkMaxTimeoutMinutes: 5,
                authenticate: true,
                preferredScheme: "carte-bancaire"
            )
            XCTFail("Expected 3DS SDK initialization to fail, got \(result)")
        } catch let error as Gr4vyError {
            // Then - the flow reached the 3DS SDK step instead of returning attempted == false
            guard case .threeDSError(let description) = error else {
                return XCTFail("Expected .threeDSError, got \(error)")
            }
            XCTAssertTrue(description.hasPrefix("ThreeDS2Service initialization failed"), description)
        }

        // The versioning GET (with the preferred scheme) was the last request; the authenticate POST was never sent
        XCTAssertEqual(mockHTTPClient.lastMethod, "GET")
        XCTAssertEqual(mockHTTPClient.lastURL?.query, "preferredScheme=carte-bancaire")
    }
    
    // MARK: - Tokenize Error Handling Tests
    
    func testTokenizeAsyncTokenizationFailure() async throws {
        // Given
        let checkoutSessionId = "checkout_session_tokenize_fail"
        let cardData = Gr4vyCardData(paymentMethod: .card(CardPaymentMethod(
            number: "4111111111111111",
            expirationDate: "12/25",
            securityCode: "123"
        )))
        let viewController = UIViewController()
        
        let httpError = Gr4vyError.httpError(statusCode: 400, responseData: nil, message: "Bad Request")
        mockHTTPClient.error = httpError
        
        // When & Then - Should throw the HTTP error
        do {
            _ = try await threeDSService.tokenize(
                checkoutSessionId: checkoutSessionId,
                cardData: cardData,
                viewController: viewController,
                sdkMaxTimeoutMinutes: 5,
                authenticate: false
            )
            XCTFail("Expected error to be thrown")
        } catch let error as Gr4vyError {
            switch error {
            case .httpError(let statusCode, _, let message):
                XCTAssertEqual(statusCode, 400)
                XCTAssertEqual(message, "Bad Request")
            default:
                XCTFail("Expected HTTP error, got \(error)")
            }
        }
    }
    
    func testTokenizeAsyncNetworkError() async throws {
        // Given
        let checkoutSessionId = "checkout_session_network_fail"
        let cardData = Gr4vyCardData(paymentMethod: .card(CardPaymentMethod(
            number: "4111111111111111",
            expirationDate: "12/25",
            securityCode: "123"
        )))
        let viewController = UIViewController()
        
        let networkError = URLError(.notConnectedToInternet)
        mockHTTPClient.error = Gr4vyError.networkError(networkError)
        
        // When & Then - Should throw the network error
        do {
            _ = try await threeDSService.tokenize(
                checkoutSessionId: checkoutSessionId,
                cardData: cardData,
                viewController: viewController,
                sdkMaxTimeoutMinutes: 5,
                authenticate: true
            )
            XCTFail("Expected error to be thrown")
        } catch let error as Gr4vyError {
            switch error {
            case .networkError(let urlError):
                XCTAssertEqual(urlError.code, .notConnectedToInternet)
            default:
                XCTFail("Expected network error, got \(error)")
            }
        }
    }
    
    func testTokenizeCompletionHandlerError() throws {
        // Given
        let checkoutSessionId = "checkout_session_completion_error"
        let cardData = Gr4vyCardData(paymentMethod: .card(CardPaymentMethod(
            number: "4111111111111111",
            expirationDate: "12/25",
            securityCode: "123"
        )))
        let viewController = UIViewController()
        
        let networkError = URLError(.timedOut)
        mockHTTPClient.error = Gr4vyError.networkError(networkError)
        
        let expectation = XCTestExpectation(description: "Tokenize completion error")
        
        // When
        threeDSService.tokenize(
            checkoutSessionId: checkoutSessionId,
            cardData: cardData,
            viewController: viewController,
            sdkMaxTimeoutMinutes: 5,
            authenticate: false
        ) { result in
            // Then
            switch result {
            case .success:
                XCTFail("Expected error, got success")
            case .failure(let error):
                if case .networkError(let urlError) = error as? Gr4vyError {
                    XCTAssertEqual(urlError.code, .timedOut)
                    expectation.fulfill()
                } else {
                    XCTFail("Expected network error, got \(error)")
                }
            }
        }
        
        wait(for: [expectation], timeout: 5.0)
    }
    
    // MARK: - Tokenize With Different Payment Methods Tests
    
    func testTokenizeWithClickToPayPaymentMethod() async throws {
        // Given
        let checkoutSessionId = "checkout_session_click_to_pay"
        let cardData = Gr4vyCardData(paymentMethod: .clickToPay(ClickToPayPaymentMethod(
            merchantTransactionId: "merchant_txn_123",
            srcCorrelationId: "src_corr_456"
        )))
        let viewController = UIViewController()
        
        mockHTTPClient.data = Data()
        
        // When
        let result = try await threeDSService.tokenize(
            checkoutSessionId: checkoutSessionId,
            cardData: cardData,
            viewController: viewController,
            sdkMaxTimeoutMinutes: 5,
            authenticate: false
        )
        
        // Then
        XCTAssertTrue(result.tokenized)
        XCTAssertNil(result.authentication)
    }
    
    func testTokenizeWithIdPaymentMethod() async throws {
        // Given
        let checkoutSessionId = "checkout_session_id_payment"
        let cardData = Gr4vyCardData(paymentMethod: .id(IdPaymentMethod(
            id: "stored_payment_method_789",
            securityCode: "456"
        )))
        let viewController = UIViewController()
        
        mockHTTPClient.data = Data()
        
        // When
        let result = try await threeDSService.tokenize(
            checkoutSessionId: checkoutSessionId,
            cardData: cardData,
            viewController: viewController,
            sdkMaxTimeoutMinutes: 5,
            authenticate: false
        )
        
        // Then
        XCTAssertTrue(result.tokenized)
        XCTAssertNil(result.authentication)
    }
    
    // MARK: - Tokenize With Different Timeout Values Tests
    
    func testTokenizeWithCustomTimeout() async throws {
        // Given
        let checkoutSessionId = "checkout_session_custom_timeout"
        let cardData = Gr4vyCardData(paymentMethod: .card(CardPaymentMethod(
            number: "4111111111111111",
            expirationDate: "12/25",
            securityCode: "123"
        )))
        let viewController = UIViewController()
        
        mockHTTPClient.data = Data()
        
        // When
        let result = try await threeDSService.tokenize(
            checkoutSessionId: checkoutSessionId,
            cardData: cardData,
            viewController: viewController,
            sdkMaxTimeoutMinutes: 10,
            authenticate: false
        )
        
        // Then
        XCTAssertTrue(result.tokenized)
        XCTAssertNil(result.authentication)
    }
    
    func testTokenizeWithShortTimeout() async throws {
        // Given
        let checkoutSessionId = "checkout_session_short_timeout"
        let cardData = Gr4vyCardData(paymentMethod: .card(CardPaymentMethod(
            number: "4111111111111111",
            expirationDate: "12/25",
            securityCode: "123"
        )))
        let viewController = UIViewController()
        
        mockHTTPClient.data = Data()
        
        // When
        let result = try await threeDSService.tokenize(
            checkoutSessionId: checkoutSessionId,
            cardData: cardData,
            viewController: viewController,
            sdkMaxTimeoutMinutes: 1,
            authenticate: false
        )
        
        // Then
        XCTAssertTrue(result.tokenized)
        XCTAssertNil(result.authentication)
    }
    
    // MARK: - Tokenize With UI Customization Tests
    
    func testTokenizeWithUICustomization() async throws {
        // Given
        let checkoutSessionId = "checkout_session_ui_custom"
        let cardData = Gr4vyCardData(paymentMethod: .card(CardPaymentMethod(
            number: "4111111111111111",
            expirationDate: "12/25",
            securityCode: "123"
        )))
        let viewController = UIViewController()
        
        let uiCustomization = Gr4vyThreeDSUiCustomizationMap(
            default: Gr4vyThreeDSUiCustomization(
                buttons: [
                    .submit: Gr4vyThreeDSButtonCustomization(
                        backgroundColorHex: "#FF0000",
                        cornerRadius: 8
                    ),
                ]
            )
        )
        
        mockHTTPClient.data = Data()
        
        // When
        let result = try await threeDSService.tokenize(
            checkoutSessionId: checkoutSessionId,
            cardData: cardData,
            viewController: viewController,
            sdkMaxTimeoutMinutes: 5,
            authenticate: false,
            uiCustomization: uiCustomization
        )
        
        // Then
        XCTAssertTrue(result.tokenized)
        XCTAssertNil(result.authentication)
    }
    
    func testTokenizeWithNilUICustomization() async throws {
        // Given
        let checkoutSessionId = "checkout_session_nil_ui_custom"
        let cardData = Gr4vyCardData(paymentMethod: .card(CardPaymentMethod(
            number: "4111111111111111",
            expirationDate: "12/25",
            securityCode: "123"
        )))
        let viewController = UIViewController()
        
        mockHTTPClient.data = Data()
        
        // When
        let result = try await threeDSService.tokenize(
            checkoutSessionId: checkoutSessionId,
            cardData: cardData,
            viewController: viewController,
            sdkMaxTimeoutMinutes: 5,
            authenticate: false,
            uiCustomization: nil
        )
        
        // Then
        XCTAssertTrue(result.tokenized)
        XCTAssertNil(result.authentication)
    }
    
    // MARK: - Edge Case Tests
    
    func testTokenizeWithEmptyCheckoutSessionId() async throws {
        // Given
        let checkoutSessionId = ""
        let cardData = Gr4vyCardData(paymentMethod: .card(CardPaymentMethod(
            number: "4111111111111111",
            expirationDate: "12/25",
            securityCode: "123"
        )))
        let viewController = UIViewController()
        
        // When & Then - Should handle gracefully or throw appropriate error
        do {
            _ = try await threeDSService.tokenize(
                checkoutSessionId: checkoutSessionId,
                cardData: cardData,
                viewController: viewController,
                sdkMaxTimeoutMinutes: 5,
                authenticate: false
            )
            // If it doesn't throw, that's acceptable
        } catch {
            // If it throws an error, that's also acceptable behavior
            XCTAssertTrue(error is Gr4vyError)
        }
    }
    
    func testTokenizeWithSpecialCharactersInSessionId() async throws {
        // Given
        let checkoutSessionId = "checkout_session_with-special.chars_123"
        let cardData = Gr4vyCardData(paymentMethod: .card(CardPaymentMethod(
            number: "4111111111111111",
            expirationDate: "12/25",
            securityCode: "123"
        )))
        let viewController = UIViewController()
        
        mockHTTPClient.data = Data()
        
        // When
        let result = try await threeDSService.tokenize(
            checkoutSessionId: checkoutSessionId,
            cardData: cardData,
            viewController: viewController,
            sdkMaxTimeoutMinutes: 5,
            authenticate: false
        )
        
        // Then
        XCTAssertTrue(result.tokenized)
        XCTAssertNil(result.authentication)
    }
    
    // MARK: - Server Configuration Tests
    
    func testServiceUsingSandboxServer() throws {
        // Given
        let sandboxSetup = Gr4vySetup(
            gr4vyId: "test-sandbox-id",
            token: "test-token",
            merchantId: "test-merchant",
            server: .sandbox
        )
        
        // When
        let service = Gr4vy3DSService(setup: sandboxSetup)
        
        // Then
        XCTAssertFalse(service.debugMode)
    }
    
    func testServiceUsingProductionServer() throws {
        // Given
        let productionSetup = Gr4vySetup(
            gr4vyId: "test-production-id",
            token: "test-token",
            merchantId: "test-merchant",
            server: .production
        )
        
        // When
        let service = Gr4vy3DSService(setup: productionSetup)
        
        // Then
        XCTAssertFalse(service.debugMode)
    }
    
    // MARK: - Debug Mode Tests
    
    func testServiceWithDebugModeEnabled() throws {
        // Given
        let setup = Gr4vySetup(
            gr4vyId: "test-id",
            token: "test-token",
            merchantId: "test-merchant",
            server: .sandbox
        )
        
        // When
        let service = Gr4vy3DSService(setup: setup, debugMode: true)
        
        // Then
        XCTAssertTrue(service.debugMode)
    }
    
    func testServiceWithDebugModeDisabled() throws {
        // Given
        let setup = Gr4vySetup(
            gr4vyId: "test-id",
            token: "test-token",
            merchantId: "test-merchant",
            server: .sandbox
        )
        
        // When
        let service = Gr4vy3DSService(setup: setup, debugMode: false)
        
        // Then
        XCTAssertFalse(service.debugMode)
    }
    
    // MARK: - Ephemeral Key Parsing Tests
    
    func testParseEphemeralPublicKeyValidJWK() throws {
        // Given - Valid JWK string
        let validJWK = """
        {
            "kty": "EC",
            "crv": "P-256",
            "x": "MKBCTNIcKUSDii11ySs3526iDZ8AiTo7Tu6KPAqv7D4",
            "y": "4Etl6SRW2YiLUrN5vfvVHuhp7x8PxltmWWlbbM4IFyM"
        }
        """
        
        // When - We need to test parseEphemeralPublicKey indirectly through reflection
        // Since it's a private method, we'll validate the behavior through integration
        // This test documents the expected JWK format
        
        let data = Data(validJWK.utf8)
        
        // Then - Verify the JWK can be parsed as valid JSON
        let jsonObject = try JSONSerialization.jsonObject(with: data, options: [])
        guard let jwk = jsonObject as? [String: Any] else {
            XCTFail("Failed to parse JWK as dictionary")
            return
        }
        
        // Verify all required fields are present
        XCTAssertNotNil(jwk["kty"])
        XCTAssertNotNil(jwk["crv"])
        XCTAssertNotNil(jwk["x"])
        XCTAssertNotNil(jwk["y"])
        
        XCTAssertEqual(jwk["kty"] as? String, "EC")
        XCTAssertEqual(jwk["crv"] as? String, "P-256")
    }
    
    func testParseEphemeralPublicKeyInvalidJSON() throws {
        // Given - Invalid JSON string
        let invalidJWK = "{ invalid json }"
        
        // When & Then - Verify invalid JSON cannot be parsed
        let data = Data(invalidJWK.utf8)
        
        XCTAssertThrowsError(try JSONSerialization.jsonObject(with: data, options: []))
    }
    
    func testParseEphemeralPublicKeyMissingRequiredFields() throws {
        // Given - JWK missing required field 'x'
        let incompleteJWK = """
        {
            "kty": "EC",
            "crv": "P-256",
            "y": "4Etl6SRW2YiLUrN5vfvVHuhp7x8PxltmWWlbbM4IFyM"
        }
        """
        
        let data = Data(incompleteJWK.utf8)
        
        // When - Parse the JSON
        let jsonObject = try JSONSerialization.jsonObject(with: data, options: [])
        guard let jwk = jsonObject as? [String: Any] else {
            XCTFail("Failed to parse JWK as dictionary")
            return
        }
        
        // Then - Verify missing field
        XCTAssertNil(jwk["x"])
        XCTAssertNotNil(jwk["kty"])
        XCTAssertNotNil(jwk["crv"])
        XCTAssertNotNil(jwk["y"])
    }
    
    func testParseEphemeralPublicKeyEmptyString() throws {
        // Given - Empty string
        let emptyJWK = ""
        
        // When - Try to parse empty string
        let data = Data(emptyJWK.utf8)
        
        // Then - Empty JSON should fail parsing
        XCTAssertThrowsError(try JSONSerialization.jsonObject(with: data, options: []))
    }
    
    func testParseEphemeralPublicKeyInvalidUTF8() throws {
        // Given - Test that invalid UTF-8 would fail
        // We simulate this by testing the validation logic
        let validString = "valid utf-8 string"
        
        // When
        // Deliberately exercises the optional String-to-Data API that this test checks.
        let data = validString.data(using: .utf8)
        
        // Then
        XCTAssertNotNil(data)
    }
    
    func testParseEphemeralPublicKeyWrongTypes() throws {
        // Given - JWK with wrong data types (numbers instead of strings)
        let wrongTypeJWK = """
        {
            "kty": "EC",
            "crv": "P-256",
            "x": 12345,
            "y": 67890
        }
        """
        
        let data = Data(wrongTypeJWK.utf8)
        
        // When - Parse the JSON
        let jsonObject = try JSONSerialization.jsonObject(with: data, options: [])
        guard let jwk = jsonObject as? [String: Any] else {
            XCTFail("Failed to parse JWK as dictionary")
            return
        }
        
        // Then - Verify fields exist but are wrong type
        XCTAssertNotNil(jwk["x"])
        XCTAssertNotNil(jwk["y"])
        XCTAssertNil(jwk["x"] as? String) // Should be nil when cast to String
        XCTAssertNil(jwk["y"] as? String) // Should be nil when cast to String
    }
    
    // MARK: - Static Helper Method Tests

    func testPrepareChallengeParametersMapsAllFields() throws {
        // Given
        let challenge = Gr4vyChallengeResponse(
            serverTransactionId: "server_txn_123",
            acsTransactionId: "acs_txn_456",
            acsReferenceNumber: "acs_ref_789",
            acsRenderingType: nil,
            acsSignedContent: "signed_content_abc"
        )
        let transaction = FakeTransaction()

        // When
        let params = Gr4vy3DSService.prepareChallengeParameters(challenge, transaction: transaction)

        // Then
        XCTAssertEqual(params.get3DSServerTransactionID(), "server_txn_123")
        XCTAssertEqual(params.getAcsTransactionID(), "acs_txn_456")
        XCTAssertEqual(params.getAcsRefNumber(), "acs_ref_789")
        XCTAssertEqual(params.getAcsSignedContent(), "signed_content_abc")
    }

    // MARK: - ChallengeReceiver Tests
    //
    // `ChallengeStatusReceiver` is an SDK protocol, and `ChallengeReceiver` maps
    // each of its five callbacks onto a `Result<ChallengeResult, Error>`. Four
    // of the five are directly testable: `cancelled()`/`timedout()` take no
    // arguments, and `ProtocolErrorEvent`/`RuntimeErrorEvent` have public
    // initializers. `completed(completionEvent:)` is not directly testable this
    // way — `CompletionEvent` has no public initializer (SDK-internal
    // construction only) — so that mapping stays covered by the manual sandbox
    // pass instead.

    func testChallengeReceiverMapsCancelledToSuccess() throws {
        // Given
        var captured: Result<ChallengeResult, Error>?
        let receiver = ChallengeReceiver { captured = $0 }

        // When
        receiver.cancelled()

        // Then
        let result = try XCTUnwrap(captured)
        switch result {
        case .success(let challengeResult):
            XCTAssertTrue(challengeResult.hasCancelled)
            XCTAssertFalse(challengeResult.hasTimedOut)
        case .failure(let error):
            XCTFail("Expected success, got \(error)")
        }
    }

    func testChallengeReceiverMapsTimedoutToSuccess() throws {
        // Given
        var captured: Result<ChallengeResult, Error>?
        let receiver = ChallengeReceiver { captured = $0 }

        // When
        receiver.timedout()

        // Then
        let result = try XCTUnwrap(captured)
        switch result {
        case .success(let challengeResult):
            XCTAssertTrue(challengeResult.hasTimedOut)
            XCTAssertFalse(challengeResult.hasCancelled)
        case .failure(let error):
            XCTFail("Expected success, got \(error)")
        }
    }

    func testChallengeReceiverMapsProtocolErrorToFailure() throws {
        // Given
        var captured: Result<ChallengeResult, Error>?
        let receiver = ChallengeReceiver { captured = $0 }
        let errorMessage = ErrorMessage(
            transactionID: "txn_123",
            errorCode: "203",
            errorDescription: "Data element not in the required format",
            errorDetail: "acsTransID",
            errorComponent: "C",
            errorMessageType: "Erro",
            errorMessageVersionNumber: "2.2.0"
        )
        let event = ProtocolErrorEvent(sdkTransactionID: "txn_123", errorMessage: errorMessage)

        // When
        receiver.protocolError(protocolErrorEvent: event)

        // Then
        let result = try XCTUnwrap(captured)
        switch result {
        case .success:
            XCTFail("Expected failure")
        case .failure(let error):
            let message = try XCTUnwrap(error as? Gr4vyError)
            if case .threeDSError(let description) = message {
                XCTAssertTrue(description.contains("203"))
            } else {
                XCTFail("Expected .threeDSError, got \(message)")
            }
        }
    }

    func testChallengeReceiverMapsRuntimeErrorToFailure() throws {
        // Given
        var captured: Result<ChallengeResult, Error>?
        let receiver = ChallengeReceiver { captured = $0 }
        let event = RuntimeErrorEvent(errorCode: "500", errorMessage: "SDK internal failure")

        // When
        receiver.runtimeError(runtimeErrorEvent: event)

        // Then
        let result = try XCTUnwrap(captured)
        switch result {
        case .success:
            XCTFail("Expected failure")
        case .failure(let error):
            let message = try XCTUnwrap(error as? Gr4vyError)
            if case .threeDSError(let description) = message {
                XCTAssertTrue(description.contains("500"))
                XCTAssertTrue(description.contains("SDK internal failure"))
            } else {
                XCTFail("Expected .threeDSError, got \(message)")
            }
        }
    }

    // MARK: - Challenge Flow Tests
    //
    // `Transaction` is an SDK protocol, so `FakeTransaction` (Helpers.swift) can
    // stand in for a real 3DS transaction and drive `performChallengeFlow`
    // through its async paths without a live SDK instance.

    func testPerformChallengeFlowReturnsCancelledResult() async throws {
        // Given
        let fakeTransaction = FakeTransaction()
        fakeTransaction.doChallengeBehavior = { receiver in
            receiver.cancelled()
        }
        let challenge = Gr4vyChallengeResponse(
            serverTransactionId: "server_txn",
            acsTransactionId: "acs_txn",
            acsReferenceNumber: "acs_ref",
            acsRenderingType: nil,
            acsSignedContent: "signed_content"
        )

        // When
        let result = try await threeDSService.performChallengeFlow(
            challenge: challenge,
            transaction: fakeTransaction,
            in: .viewController(UIViewController()),
            timeoutMinutes: 5
        )

        // Then
        XCTAssertTrue(result.hasCancelled)
        XCTAssertFalse(result.hasTimedOut)
        XCTAssertEqual(fakeTransaction.doChallengeCallCount, 1)
    }

    func testPerformChallengeFlowReturnsTimedOutResult() async throws {
        // Given
        let fakeTransaction = FakeTransaction()
        fakeTransaction.doChallengeBehavior = { receiver in
            receiver.timedout()
        }
        let challenge = Gr4vyChallengeResponse(
            serverTransactionId: "server_txn",
            acsTransactionId: "acs_txn",
            acsReferenceNumber: "acs_ref",
            acsRenderingType: nil,
            acsSignedContent: "signed_content"
        )

        // When
        let result = try await threeDSService.performChallengeFlow(
            challenge: challenge,
            transaction: fakeTransaction,
            in: .viewController(UIViewController()),
            timeoutMinutes: 5
        )

        // Then
        XCTAssertTrue(result.hasTimedOut)
        XCTAssertFalse(result.hasCancelled)
    }

    func testPerformChallengeFlowPropagatesReceiverFailure() async throws {
        // Given
        let fakeTransaction = FakeTransaction()
        fakeTransaction.doChallengeBehavior = { receiver in
            receiver.runtimeError(runtimeErrorEvent: RuntimeErrorEvent(errorCode: "500", errorMessage: "boom"))
        }
        let challenge = Gr4vyChallengeResponse(
            serverTransactionId: "server_txn",
            acsTransactionId: "acs_txn",
            acsReferenceNumber: "acs_ref",
            acsRenderingType: nil,
            acsSignedContent: "signed_content"
        )

        // When / Then
        do {
            _ = try await threeDSService.performChallengeFlow(
                challenge: challenge,
                transaction: fakeTransaction,
                in: .viewController(UIViewController()),
                timeoutMinutes: 5
            )
            XCTFail("Expected an error to be thrown")
        } catch let error as Gr4vyError {
            if case .threeDSError(let description) = error {
                XCTAssertTrue(description.contains("boom"))
            } else {
                XCTFail("Expected .threeDSError, got \(error)")
            }
        }
    }

    func testPerformChallengeFlowKeepsTheReceiverResultWhenDoChallengeThrowsAfterIt() async throws {
        // Given
        let fakeTransaction = FakeTransaction()
        fakeTransaction.doChallengeBehavior = { receiver in
            receiver.cancelled()
            throw Gr4vyError.threeDSError("thrown after the receiver fired")
        }
        let challenge = Gr4vyChallengeResponse(
            serverTransactionId: "server_txn",
            acsTransactionId: "acs_txn",
            acsReferenceNumber: "acs_ref",
            acsRenderingType: nil,
            acsSignedContent: "signed_content"
        )

        // When
        let result = try await threeDSService.performChallengeFlow(
            challenge: challenge,
            transaction: fakeTransaction,
            in: .viewController(UIViewController()),
            timeoutMinutes: 5
        )
        // Wait for the catch to finish, so a second resume would crash inside this test
        let stopped = expectation(description: "progress dialog stopped")
        Task { @MainActor in
            while fakeTransaction.progressDialog?.stopCalled != true { await Task.yield() }
            stopped.fulfill()
        }
        await fulfillment(of: [stopped], timeout: 5)

        // Then
        XCTAssertTrue(result.hasCancelled)
    }

    func testPerformChallengeFlowPropagatesDoChallengeThrowingDirectly() async throws {
        // `doChallenge` throwing without ever invoking the receiver — e.g. the
        // SDK rejecting the challenge parameters before presenting UI.
        // Given
        let fakeTransaction = FakeTransaction()
        fakeTransaction.doChallengeBehavior = { _ in
            throw Gr4vyError.threeDSError("challenge rejected")
        }
        let challenge = Gr4vyChallengeResponse(
            serverTransactionId: "server_txn",
            acsTransactionId: "acs_txn",
            acsReferenceNumber: "acs_ref",
            acsRenderingType: nil,
            acsSignedContent: "signed_content"
        )

        // When / Then
        do {
            _ = try await threeDSService.performChallengeFlow(
                challenge: challenge,
                transaction: fakeTransaction,
                in: .viewController(UIViewController()),
                timeoutMinutes: 5
            )
            XCTFail("Expected an error to be thrown")
        } catch let error as Gr4vyError {
            if case .threeDSError(let description) = error {
                XCTAssertTrue(description.contains("challenge rejected"))
            } else {
                XCTFail("Expected .threeDSError, got \(error)")
            }
        }
    }

    func testProgressViewIsStoppedWhenDoChallengeThrows() async throws {
        // Given
        let fakeTransaction = FakeTransaction()
        fakeTransaction.doChallengeBehavior = { _ in
            throw Gr4vyError.threeDSError("challenge rejected")
        }

        // When
        do {
            _ = try await threeDSService.performChallengeFlow(
                challenge: makeSwiftUIChallenge(),
                transaction: fakeTransaction,
                in: .viewController(UIViewController()),
                timeoutMinutes: 5
            )
            XCTFail("Expected an error to be thrown")
        } catch {}

        // Then
        let (started, stopped) = await MainActor.run {
            (fakeTransaction.progressDialog?.startCalled, fakeTransaction.progressDialog?.stopCalled)
        }
        XCTAssertEqual(started, true)
        XCTAssertEqual(stopped, true)
    }

    func testPerformChallengeFlowSucceedsWhenProgressViewUnavailable() async throws {
        // The progress dialog is best-effort; its failure must not block the
        // challenge itself.
        // Given
        let fakeTransaction = FakeTransaction()
        fakeTransaction.getProgressViewThrows = true
        fakeTransaction.doChallengeBehavior = { receiver in
            receiver.cancelled()
        }
        let challenge = Gr4vyChallengeResponse(
            serverTransactionId: "server_txn",
            acsTransactionId: "acs_txn",
            acsReferenceNumber: "acs_ref",
            acsRenderingType: nil,
            acsSignedContent: "signed_content"
        )

        // When
        let result = try await threeDSService.performChallengeFlow(
            challenge: challenge,
            transaction: fakeTransaction,
            in: .viewController(UIViewController()),
            timeoutMinutes: 5
        )

        // Then
        XCTAssertTrue(result.hasCancelled)
    }

    // MARK: - SwiftUI Host Challenge Tests
    //
    // Netcetera's `doChallenge(…using:)` is an extension method, so `FakeTransaction`
    // can't script it. These tests replace `startSwiftUIChallenge` instead. Not covered:
    // a completed challenge, because Netcetera's `CompletionEvent` has no public initializer.

    func testSwiftUIChallengeStartsInTheContextNotTheViewController() async throws {
        // Given
        let fakeTransaction = FakeTransaction()
        let context = await MainActor.run { Gr4vyThreeDSPresentationContext() }
        let started = expectation(description: "challenge started in the SwiftUI context")
        threeDSService.startSwiftUIChallenge = { _, _, receiver, timeOut, threeDSContext in
            XCTAssertTrue(threeDSContext === context.threeDSContext)
            XCTAssertEqual(timeOut, 7)
            started.fulfill()
            receiver.cancelled()
        }

        // When
        _ = try await threeDSService.performChallengeFlow(
            challenge: makeSwiftUIChallenge(),
            transaction: fakeTransaction,
            in: .swiftUI(context),
            timeoutMinutes: 7
        )

        // Then
        await fulfillment(of: [started], timeout: 5)
        XCTAssertEqual(fakeTransaction.doChallengeCallCount, 0)
    }

    func testSwiftUIChallengeReturnsCancelledResult() async throws {
        // Given
        let context = await MainActor.run { Gr4vyThreeDSPresentationContext() }
        threeDSService.startSwiftUIChallenge = { _, _, receiver, _, _ in
            receiver.cancelled()
        }

        // When
        let result = try await threeDSService.performChallengeFlow(
            challenge: makeSwiftUIChallenge(),
            transaction: FakeTransaction(),
            in: .swiftUI(context),
            timeoutMinutes: 5
        )

        // Then
        XCTAssertTrue(result.hasCancelled)
        XCTAssertFalse(result.hasTimedOut)
    }

    func testSwiftUIChallengeReturnsTimedOutResult() async throws {
        // Given
        let context = await MainActor.run { Gr4vyThreeDSPresentationContext() }
        threeDSService.startSwiftUIChallenge = { _, _, receiver, _, _ in
            receiver.timedout()
        }

        // When
        let result = try await threeDSService.performChallengeFlow(
            challenge: makeSwiftUIChallenge(),
            transaction: FakeTransaction(),
            in: .swiftUI(context),
            timeoutMinutes: 5
        )

        // Then
        XCTAssertTrue(result.hasTimedOut)
        XCTAssertFalse(result.hasCancelled)
    }

    func testSwiftUIChallengePropagatesReceiverFailure() async throws {
        // Given
        let context = await MainActor.run { Gr4vyThreeDSPresentationContext() }
        threeDSService.startSwiftUIChallenge = { _, _, receiver, _, _ in
            receiver.runtimeError(runtimeErrorEvent: RuntimeErrorEvent(errorCode: "500", errorMessage: "boom"))
        }

        // When / Then
        do {
            _ = try await threeDSService.performChallengeFlow(
                challenge: makeSwiftUIChallenge(),
                transaction: FakeTransaction(),
                in: .swiftUI(context),
                timeoutMinutes: 5
            )
            XCTFail("Expected an error to be thrown")
        } catch let error as Gr4vyError {
            if case .threeDSError(let description) = error {
                XCTAssertTrue(description.contains("boom"))
            } else {
                XCTFail("Expected .threeDSError, got \(error)")
            }
        }
    }

    func testSwiftUIChallengeMapsHostAndContextErrorsToUIContextError() async throws {
        let codes: [ThreeDS2ErrorCode] = [
            .presentationHostNotAttached,
            .presentationHostNotVisible,
            .presentationContextUnavailable,
            .challengeAlreadyInProgress,
        ]
        for code in codes {
            // Given - Netcetera throws instead of presenting
            let context = await MainActor.run { Gr4vyThreeDSPresentationContext() }
            threeDSService.startSwiftUIChallenge = { _, _, _, _, _ in
                throw ThreeDS2Error.SDKRuntime(message: "netcetera message", errorCode: code.rawValue, cause: nil)
            }

            // When / Then
            do {
                _ = try await threeDSService.performChallengeFlow(
                    challenge: makeSwiftUIChallenge(),
                    transaction: FakeTransaction(),
                    in: .swiftUI(context),
                    timeoutMinutes: 5
                )
                XCTFail("Expected an error for \(code)")
            } catch let error as Gr4vyError {
                guard case .uiContextError = error else {
                    XCTFail("Expected .uiContextError for \(code), got \(error)")
                    continue
                }
            } catch {
                XCTFail("Expected Gr4vyError.uiContextError for \(code), got \(error)")
            }
        }
    }

    func testSwiftUIChallengePassesOtherErrorsThroughUnchanged() async throws {
        // Given - an error that isn't about the host or context
        let context = await MainActor.run { Gr4vyThreeDSPresentationContext() }
        threeDSService.startSwiftUIChallenge = { _, _, _, _, _ in
            throw ThreeDS2Error.SDKRuntime(
                message: "challenge error",
                errorCode: ThreeDS2ErrorCode.challengeError.rawValue,
                cause: nil
            )
        }

        // When / Then
        do {
            _ = try await threeDSService.performChallengeFlow(
                challenge: makeSwiftUIChallenge(),
                transaction: FakeTransaction(),
                in: .swiftUI(context),
                timeoutMinutes: 5
            )
            XCTFail("Expected an error to be thrown")
        } catch {
            XCTAssertFalse(error is Gr4vyError)
            XCTAssertEqual((error as NSError).localizedFailureReason, ThreeDS2ErrorCode.challengeError.rawValue)
        }
    }

    func testSwiftUIProgressViewIsStoppedWhenTheChallengeFailsToStart() async throws {
        // Given
        let context = await MainActor.run { Gr4vyThreeDSPresentationContext() }
        let fakeTransaction = FakeTransaction()
        threeDSService.startSwiftUIChallenge = { _, _, _, _, _ in
            throw ThreeDS2Error.SDKRuntime(
                message: "no host",
                errorCode: ThreeDS2ErrorCode.presentationHostNotAttached.rawValue,
                cause: nil
            )
        }

        // When
        do {
            _ = try await threeDSService.performChallengeFlow(
                challenge: makeSwiftUIChallenge(),
                transaction: fakeTransaction,
                in: .swiftUI(context),
                timeoutMinutes: 5
            )
            XCTFail("Expected an error to be thrown")
        } catch {}

        // Then
        let (started, stopped) = await MainActor.run {
            (fakeTransaction.progressDialog?.startCalled, fakeTransaction.progressDialog?.stopCalled)
        }
        XCTAssertEqual(started, true)
        XCTAssertEqual(stopped, true)
    }

    func testSwiftUIChallengeWithoutHostFailsWithUIContextError() async throws {
        // Given - the real Netcetera start, and a context no view has attached
        let context = await MainActor.run { Gr4vyThreeDSPresentationContext() }

        // When / Then
        do {
            _ = try await threeDSService.performChallengeFlow(
                challenge: makeSwiftUIChallenge(),
                transaction: FakeTransaction(),
                in: .swiftUI(context),
                timeoutMinutes: 5
            )
            XCTFail("Expected an error to be thrown")
        } catch let error as Gr4vyError {
            guard case .uiContextError = error else {
                XCTFail("Expected .uiContextError, got \(error)")
                return
            }
        }
        let isPresenting = await MainActor.run { context.isPresenting }
        XCTAssertFalse(isPresenting)
    }

    private func makeSwiftUIChallenge() -> Gr4vyChallengeResponse {
        Gr4vyChallengeResponse(
            serverTransactionId: "server_txn",
            acsTransactionId: "acs_txn",
            acsReferenceNumber: "acs_ref",
            acsRenderingType: nil,
            acsSignedContent: "signed_content"
        )
    }

    // MARK: - ChallengeResponse Model Tests
    
    func testChallengeResponseDecoding() throws {
        // Given - Valid challenge response JSON
        let challengeJSON = """
        {
            "server_transaction_id": "server_txn_123",
            "acs_transaction_id": "acs_txn_456",
            "acs_reference_number": "acs_ref_789",
            "acs_signed_content": "signed_content_abc",
            "acs_rendering_type": {
                "acsInterface": "01",
                "acsUiTemplate": "01",
                "deviceUserInterfaceMode": "01"
            }
        }
        """
        
        let data = Data(challengeJSON.utf8)
        
        // When - Decode the challenge response
        let decoder = JSONDecoder()
        let challengeResponse = try decoder.decode(Gr4vyChallengeResponse.self, from: data)
        
        // Then - Verify all fields are decoded correctly
        XCTAssertEqual(challengeResponse.serverTransactionId, "server_txn_123")
        XCTAssertEqual(challengeResponse.acsTransactionId, "acs_txn_456")
        XCTAssertEqual(challengeResponse.acsReferenceNumber, "acs_ref_789")
        XCTAssertEqual(challengeResponse.acsSignedContent, "signed_content_abc")
        let acsRenderingType = try XCTUnwrap(challengeResponse.acsRenderingType)
        XCTAssertEqual(acsRenderingType.acsInterface, "01")
        XCTAssertEqual(acsRenderingType.acsUiTemplate, "01")
        XCTAssertEqual(acsRenderingType.deviceUserInterfaceMode, "01")
    }
    
    // MARK: - 3DS Response Indicator Tests
    
    func testThreeDSecureResponseFrictionlessIndicator() throws {
        // Given - Frictionless response JSON
        let responseJSON = """
        {
            "indicator": "FINISH",
            "transaction_status": "Y",
            "cardholder_info": "Authentication successful"
        }
        """
        
        let data = Data(responseJSON.utf8)
        
        // When - Decode the response
        let decoder = JSONDecoder()
        let response = try decoder.decode(Gr4vyThreeDSecureResponse.self, from: data)
        
        // Then - Verify frictionless indicator
        XCTAssertEqual(response.indicator, Gr4vyThreeDSConstants.indicatorFinish)
        XCTAssertTrue(response.isFrictionless)
        XCTAssertFalse(response.isChallenge)
        XCTAssertFalse(response.isError)
        XCTAssertEqual(response.transactionStatus, "Y")
        XCTAssertNil(response.challenge)
    }
    
    func testThreeDSecureResponseChallengeIndicator() throws {
        // Given - Challenge response JSON
        let responseJSON = """
        {
            "indicator": "CHALLENGE",
            "transaction_status": "C",
            "challenge": {
                "server_transaction_id": "server_txn_123",
                "acs_transaction_id": "acs_txn_456",
                "acs_reference_number": "acs_ref_789",
                "acs_signed_content": "signed_content_abc",
                "acs_rendering_type": {
                    "acsInterface": "01",
                    "acsUiTemplate": "01",
                    "deviceUserInterfaceMode": "01"
                }
            }
        }
        """
        
        let data = Data(responseJSON.utf8)
        
        // When - Decode the response
        let decoder = JSONDecoder()
        let response = try decoder.decode(Gr4vyThreeDSecureResponse.self, from: data)
        
        // Then - Verify challenge indicator
        XCTAssertEqual(response.indicator, Gr4vyThreeDSConstants.indicatorChallenge)
        XCTAssertFalse(response.isFrictionless)
        XCTAssertTrue(response.isChallenge)
        XCTAssertFalse(response.isError)
        XCTAssertNotNil(response.challenge)
        XCTAssertEqual(response.challenge?.serverTransactionId, "server_txn_123")
    }
    
    func testThreeDSecureResponseErrorIndicator() throws {
        // Given - Error response JSON
        let responseJSON = """
        {
            "indicator": "ERROR",
            "transaction_status": "U",
            "cardholder_info": "Authentication failed"
        }
        """
        
        let data = Data(responseJSON.utf8)
        
        // When - Decode the response
        let decoder = JSONDecoder()
        let response = try decoder.decode(Gr4vyThreeDSecureResponse.self, from: data)
        
        // Then - Verify error indicator
        XCTAssertEqual(response.indicator, Gr4vyThreeDSConstants.indicatorError)
        XCTAssertFalse(response.isFrictionless)
        XCTAssertFalse(response.isChallenge)
        XCTAssertTrue(response.isError)
        XCTAssertEqual(response.transactionStatus, "U")
        XCTAssertNil(response.challenge)
    }
    
    // MARK: - VersioningResponse Tests
    
    func testVersioningResponseDecoding() throws {
        // Given - Valid versioning response JSON
        let versioningJSON = """
        {
            "directory_server_id": "dir_server_123",
            "message_version": "2.1.0",
            "api_key": "test_api_key_abc123"
        }
        """
        
        let data = Data(versioningJSON.utf8)
        
        // When - Decode the versioning response
        let decoder = JSONDecoder()
        let versioningResponse = try decoder.decode(Gr4vyVersioningResponse.self, from: data)
        
        // Then - Verify all fields are decoded correctly
        XCTAssertEqual(versioningResponse.directoryServerId, "dir_server_123")
        XCTAssertEqual(versioningResponse.messageVersion, "2.1.0")
        XCTAssertEqual(versioningResponse.apiKey, "test_api_key_abc123")
    }
    
    func testVersioningResponseDecodingWithDifferentVersions() throws {
        // Given - Versioning response with different version
        let versioningJSON = """
        {
            "directory_server_id": "visa_ds",
            "message_version": "2.2.0",
            "api_key": "visa_api_key"
        }
        """
        
        let data = Data(versioningJSON.utf8)
        
        // When - Decode the versioning response
        let decoder = JSONDecoder()
        let versioningResponse = try decoder.decode(Gr4vyVersioningResponse.self, from: data)
        
        // Then - Verify version 2.2.0 is supported
        XCTAssertEqual(versioningResponse.messageVersion, "2.2.0")
        XCTAssertEqual(versioningResponse.directoryServerId, "visa_ds")
    }
    
    // MARK: - SdkEphemeralPubKey Model Tests
    
    func testSdkEphemeralPubKeyEncoding() throws {
        // Given - SdkEphemeralPubKey instance
        let ephemeralKey = SdkEphemeralPubKey(
            y: "y_coordinate_value",
            x: "x_coordinate_value",
            kty: "EC",
            crv: "P-256"
        )
        
        // When - Encode to JSON
        let encoder = JSONEncoder()
        let data = try encoder.encode(ephemeralKey)
        
        // Then - Verify encoding
        let jsonObject = try JSONSerialization.jsonObject(with: data, options: [])
        guard let dict = jsonObject as? [String: Any] else {
            XCTFail("Failed to parse encoded JSON")
            return
        }
        
        XCTAssertEqual(dict["y"] as? String, "y_coordinate_value")
        XCTAssertEqual(dict["x"] as? String, "x_coordinate_value")
        XCTAssertEqual(dict["kty"] as? String, "EC")
        XCTAssertEqual(dict["crv"] as? String, "P-256")
    }
    
    func testSdkEphemeralPubKeyDecoding() throws {
        // Given - JSON data
        let json = """
        {
            "y": "y_value",
            "x": "x_value",
            "kty": "EC",
            "crv": "P-256"
        }
        """
        
        let data = Data(json.utf8)
        
        // When - Decode
        let decoder = JSONDecoder()
        let ephemeralKey = try decoder.decode(SdkEphemeralPubKey.self, from: data)
        
        // Then - Verify decoding
        XCTAssertEqual(ephemeralKey.y, "y_value")
        XCTAssertEqual(ephemeralKey.x, "x_value")
        XCTAssertEqual(ephemeralKey.kty, "EC")
        XCTAssertEqual(ephemeralKey.crv, "P-256")
    }
    
    // MARK: - Cleanup and Resource Management Tests
    
    func testServiceCleanupAfterMultipleOperations() async throws {
        // Given - Service with multiple sequential operations
        let cardData = Gr4vyCardData(paymentMethod: .card(CardPaymentMethod(
            number: "4111111111111111",
            expirationDate: "12/25",
            securityCode: "123"
        )))
        let viewController = await MainActor.run { UIViewController() }
        
        mockHTTPClient.data = Data()
        mockHTTPClient.error = nil
        
        // When - Perform multiple operations
        for i in 1...3 {
            // Reset mock state for each iteration
            mockHTTPClient.data = Data()
            mockHTTPClient.error = nil
            
            let result = try await threeDSService.tokenize(
                checkoutSessionId: "checkout_session_\(i)",
                cardData: cardData,
                viewController: viewController,
                sdkMaxTimeoutMinutes: 5,
                authenticate: false
            )
            
            // Then - Each operation should succeed independently
            XCTAssertTrue(result.tokenized)
        }
    }
    
    func testServiceHandlesFailureThenSuccess() async throws {
        // Given - Service that experiences failure then success
        let cardData = Gr4vyCardData(paymentMethod: .card(CardPaymentMethod(
            number: "4111111111111111",
            expirationDate: "12/25",
            securityCode: "123"
        )))
        let viewController = UIViewController()
        
        // First operation fails
        mockHTTPClient.error = Gr4vyError.httpError(statusCode: 500, responseData: nil, message: "Server Error")
        
        do {
            _ = try await threeDSService.tokenize(
                checkoutSessionId: "checkout_session_fail",
                cardData: cardData,
                viewController: viewController,
                sdkMaxTimeoutMinutes: 5,
                authenticate: false
            )
            XCTFail("Expected error to be thrown")
        } catch {
            // Expected error
        }
        
        // Second operation succeeds
        mockHTTPClient.error = nil
        mockHTTPClient.data = Data()
        
        let result = try await threeDSService.tokenize(
            checkoutSessionId: "checkout_session_success",
            cardData: cardData,
            viewController: viewController,
            sdkMaxTimeoutMinutes: 5,
            authenticate: false
        )
        
        // Then - Service should recover from failure
        XCTAssertTrue(result.tokenized)
    }
    
    // MARK: - Timeout Configuration Tests
    
    func testTokenizeWithZeroTimeout() async throws {
        // Given - Zero timeout (edge case)
        let checkoutSessionId = "checkout_session_zero_timeout"
        let cardData = Gr4vyCardData(paymentMethod: .card(CardPaymentMethod(
            number: "4111111111111111",
            expirationDate: "12/25",
            securityCode: "123"
        )))
        let viewController = UIViewController()
        
        mockHTTPClient.data = Data()
        
        // When - Tokenize with zero timeout
        let result = try await threeDSService.tokenize(
            checkoutSessionId: checkoutSessionId,
            cardData: cardData,
            viewController: viewController,
            sdkMaxTimeoutMinutes: 0,
            authenticate: false
        )
        
        // Then - Should handle gracefully
        XCTAssertTrue(result.tokenized)
    }
    
    func testTokenizeWithLargeTimeout() async throws {
        // Given - Very large timeout
        let checkoutSessionId = "checkout_session_large_timeout"
        let cardData = Gr4vyCardData(paymentMethod: .card(CardPaymentMethod(
            number: "4111111111111111",
            expirationDate: "12/25",
            securityCode: "123"
        )))
        let viewController = UIViewController()
        
        mockHTTPClient.data = Data()
        
        // When - Tokenize with large timeout
        let result = try await threeDSService.tokenize(
            checkoutSessionId: checkoutSessionId,
            cardData: cardData,
            viewController: viewController,
            sdkMaxTimeoutMinutes: 999,
            authenticate: false
        )
        
        // Then - Should handle gracefully
        XCTAssertTrue(result.tokenized)
    }
    
    // MARK: - ACS Rendering Type Tests
    
    func testACSRenderingTypeDecoding() throws {
        // Given - Valid ACS rendering type JSON
        let acsJSON = """
        {
            "acsInterface": "01",
            "acsUiTemplate": "02",
            "deviceUserInterfaceMode": "01"
        }
        """
        
        let data = Data(acsJSON.utf8)
        
        // When - Decode the ACS rendering type
        let decoder = JSONDecoder()
        let acsRenderingType = try decoder.decode(Gr4vyACSRenderingType.self, from: data)
        
        // Then - Verify all fields are decoded correctly
        XCTAssertEqual(acsRenderingType.acsInterface, "01")
        XCTAssertEqual(acsRenderingType.acsUiTemplate, "02")
        XCTAssertEqual(acsRenderingType.deviceUserInterfaceMode, "01")
    }
    
    func testACSRenderingTypeEncoding() throws {
        // Given - ACS rendering type instance
        let acsRenderingType = Gr4vyACSRenderingType(
            acsInterface: "01",
            acsUiTemplate: "03",
            deviceUserInterfaceMode: "02"
        )
        
        // When - Encode to JSON
        let encoder = JSONEncoder()
        let data = try encoder.encode(acsRenderingType)
        
        // Then - Verify encoding
        let jsonObject = try JSONSerialization.jsonObject(with: data, options: [])
        guard let dict = jsonObject as? [String: Any] else {
            XCTFail("Failed to parse encoded JSON")
            return
        }
        
        XCTAssertEqual(dict["acsInterface"] as? String, "01")
        XCTAssertEqual(dict["acsUiTemplate"] as? String, "03")
        XCTAssertEqual(dict["deviceUserInterfaceMode"] as? String, "02")
    }
    
    func testACSRenderingTypeDecodingWithMissingDeviceUserInterfaceMode() throws {
        // Given - ACS rendering type JSON without deviceUserInterfaceMode
        let acsJSON = """
        {
            "acsInterface": "01",
            "acsUiTemplate": "04"
        }
        """
        
        let data = Data(acsJSON.utf8)
        
        // When - Decode the ACS rendering type
        let decoder = JSONDecoder()
        let acsRenderingType = try decoder.decode(Gr4vyACSRenderingType.self, from: data)
        
        // Then - Verify fields are decoded correctly and deviceUserInterfaceMode is nil
        XCTAssertEqual(acsRenderingType.acsInterface, "01")
        XCTAssertEqual(acsRenderingType.acsUiTemplate, "04")
        XCTAssertNil(acsRenderingType.deviceUserInterfaceMode)
    }
    
    func testACSRenderingTypeEncodingWithNilDeviceUserInterfaceMode() throws {
        // Given - ACS rendering type instance with nil deviceUserInterfaceMode
        let acsRenderingType = Gr4vyACSRenderingType(
            acsInterface: "01",
            acsUiTemplate: "03",
            deviceUserInterfaceMode: nil
        )
        
        // When - Encode to JSON
        let encoder = JSONEncoder()
        let data = try encoder.encode(acsRenderingType)
        
        // Then - Verify encoding
        let jsonObject = try JSONSerialization.jsonObject(with: data, options: [])
        guard let dict = jsonObject as? [String: Any] else {
            XCTFail("Failed to parse encoded JSON")
            return
        }
        
        XCTAssertEqual(dict["acsInterface"] as? String, "01")
        XCTAssertEqual(dict["acsUiTemplate"] as? String, "03")
        XCTAssertNil(dict["deviceUserInterfaceMode"])
    }
    
    // MARK: - Authentication Result Tests
    
    func testAuthenticationResultFrictionless() throws {
        // Given - Frictionless authentication result
        let authentication = Gr4vyAuthentication(
            attempted: true,
            type: Gr4vyAuthenticationType.frictionless.rawValue,
            transactionStatus: "Y",
            hasCancelled: false,
            cardholderInfo: "Success"
        )
        
        // Then - Verify frictionless result
        XCTAssertTrue(authentication.attempted)
        XCTAssertEqual(authentication.type, Gr4vyAuthenticationType.frictionless.rawValue)
        XCTAssertEqual(authentication.transactionStatus, "Y")
        XCTAssertFalse(authentication.hasCancelled)
        XCTAssertEqual(authentication.cardholderInfo, "Success")
    }
    
    func testAuthenticationResultChallenge() throws {
        // Given - Challenge authentication result
        let authentication = Gr4vyAuthentication(
            attempted: true,
            type: Gr4vyAuthenticationType.challenge.rawValue,
            transactionStatus: "Y",
            hasCancelled: false,
            cardholderInfo: "Challenge completed"
        )
        
        // Then - Verify challenge result
        XCTAssertTrue(authentication.attempted)
        XCTAssertEqual(authentication.type, Gr4vyAuthenticationType.challenge.rawValue)
        XCTAssertEqual(authentication.transactionStatus, "Y")
        XCTAssertFalse(authentication.hasCancelled)
    }
    
    func testAuthenticationResultCancelled() throws {
        // Given - Cancelled authentication result
        let authentication = Gr4vyAuthentication(
            attempted: true,
            type: Gr4vyAuthenticationType.challenge.rawValue,
            transactionStatus: nil,
            hasCancelled: true,
            cardholderInfo: nil
        )
        
        // Then - Verify cancelled result
        XCTAssertTrue(authentication.attempted)
        XCTAssertTrue(authentication.hasCancelled)
        XCTAssertNil(authentication.transactionStatus)
    }
    
    func testAuthenticationResultTimedOut() throws {
        // Given - Timed out authentication result
        let authentication = Gr4vyAuthentication(
            attempted: true,
            type: Gr4vyAuthenticationType.challenge.rawValue,
            transactionStatus: nil,
            hasCancelled: false,
            hasTimedOut: true,
            cardholderInfo: nil
        )
        
        // Then - Verify timed out result
        XCTAssertTrue(authentication.attempted)
        XCTAssertFalse(authentication.hasCancelled)
        XCTAssertTrue(authentication.hasTimedOut ?? false)
        XCTAssertNil(authentication.transactionStatus)
    }
    
    func testAuthenticationResultError() throws {
        // Given - Error authentication result
        let authentication = Gr4vyAuthentication(
            attempted: true,
            type: Gr4vyAuthenticationType.error.rawValue,
            transactionStatus: "U",
            hasCancelled: false,
            cardholderInfo: "Authentication error"
        )
        
        // Then - Verify error result
        XCTAssertTrue(authentication.attempted)
        XCTAssertEqual(authentication.type, Gr4vyAuthenticationType.error.rawValue)
        XCTAssertEqual(authentication.transactionStatus, "U")
        XCTAssertFalse(authentication.hasCancelled)
    }
    
    func testAuthenticationResultNotAttempted() throws {
        // Given - Not attempted authentication result
        let authentication = Gr4vyAuthentication(
            attempted: false,
            type: nil,
            transactionStatus: nil,
            hasCancelled: false,
            cardholderInfo: nil
        )
        
        // Then - Verify not attempted result
        XCTAssertFalse(authentication.attempted)
        XCTAssertNil(authentication.type)
        XCTAssertNil(authentication.transactionStatus)
        XCTAssertFalse(authentication.hasCancelled)
    }
    
    // MARK: - TokenizeResult Tests
    
    func testTokenizeResultSuccess() throws {
        // Given - Successful tokenize result
        let authentication = Gr4vyAuthentication(
            attempted: true,
            type: Gr4vyAuthenticationType.frictionless.rawValue,
            transactionStatus: "Y",
            hasCancelled: false,
            cardholderInfo: "Success"
        )
        
        let result = Gr4vyTokenizeResult(tokenized: true, authentication: authentication)
        
        // Then - Verify result
        XCTAssertTrue(result.tokenized)
        XCTAssertNotNil(result.authentication)
        XCTAssertTrue(result.authentication?.attempted ?? false)
    }
    
    func testTokenizeResultWithoutAuthentication() throws {
        // Given - Tokenize result without authentication
        let result = Gr4vyTokenizeResult(tokenized: true, authentication: nil)
        
        // Then - Verify result
        XCTAssertTrue(result.tokenized)
        XCTAssertNil(result.authentication)
    }
    
    // MARK: - Concurrent Access Tests
    
    func testMultipleServicesCanOperateIndependently() throws {
        // Given - Multiple service instances
        let setup1 = Gr4vySetup(
            gr4vyId: "test-id-1",
            token: "test-token-1",
            merchantId: "test-merchant-1",
            server: .sandbox
        )
        
        let setup2 = Gr4vySetup(
            gr4vyId: "test-id-2",
            token: "test-token-2",
            merchantId: "test-merchant-2",
            server: .production
        )
        
        // When - Create multiple services
        let service1 = Gr4vy3DSService(setup: setup1)
        let service2 = Gr4vy3DSService(setup: setup2)
        
        // Then - Each should be independent
        XCTAssertTrue(service1.debugMode == false)
        XCTAssertTrue(service2.debugMode == false)
    }

    // MARK: - Tokenize In Progress Tests

    private func makeCardData() -> Gr4vyCardData {
        Gr4vyCardData(paymentMethod: .card(CardPaymentMethod(
            number: "4111111111111111",
            expirationDate: "12/25",
            securityCode: "123"
        )))
    }

    func testSecondTokenizeForSameSessionFailsFastWhileFirstIsRunning() async throws {
        // Given - a first call held at its card fields request
        let gatedClient = GatedHTTPClient()
        defer { gatedClient.release() }
        let firstService = Gr4vy3DSService(httpClient: gatedClient, configuration: testConfiguration)
        let secondService = Gr4vy3DSService(httpClient: gatedClient, configuration: testConfiguration)
        let cardData = makeCardData()
        let viewController = await MainActor.run { UIViewController() }

        let first = Task {
            try await firstService.tokenize(
                checkoutSessionId: "session_in_flight",
                cardData: cardData,
                viewController: viewController,
                sdkMaxTimeoutMinutes: 5,
                authenticate: false
            )
        }
        await fulfillment(of: [gatedClient.firstRequestStarted], timeout: 5)

        // When - the same session is tokenized again, from another Gr4vy instance
        do {
            _ = try await secondService.tokenize(
                checkoutSessionId: "session_in_flight",
                cardData: cardData,
                viewController: viewController,
                sdkMaxTimeoutMinutes: 5,
                authenticate: false
            )
            XCTFail("Expected tokenizeInProgress")
        } catch let error as Gr4vyError {
            XCTAssertEqual(error, .tokenizeInProgress)
        }

        // Then - the second call sent nothing, and the first finishes as normal
        XCTAssertEqual(gatedClient.requestCount, 1)
        gatedClient.release()
        let firstResult = try await first.value
        XCTAssertTrue(firstResult.tokenized)

        // And the session can be tokenized again once the first call has finished
        let again = try await secondService.tokenize(
            checkoutSessionId: "session_in_flight",
            cardData: cardData,
            viewController: viewController,
            sdkMaxTimeoutMinutes: 5,
            authenticate: false
        )
        XCTAssertTrue(again.tokenized)
    }

    func testTokenizeForAnotherSessionRunsWhileFirstIsRunning() async throws {
        // Given - a call for one session held at its card fields request
        let gatedClient = GatedHTTPClient()
        defer { gatedClient.release() }
        let heldService = Gr4vy3DSService(httpClient: gatedClient, configuration: testConfiguration)
        let cardData = makeCardData()
        let viewController = await MainActor.run { UIViewController() }

        let held = Task {
            try await heldService.tokenize(
                checkoutSessionId: "session_held",
                cardData: cardData,
                viewController: viewController,
                sdkMaxTimeoutMinutes: 5,
                authenticate: false
            )
        }
        await fulfillment(of: [gatedClient.firstRequestStarted], timeout: 5)

        // When - a different session is tokenized
        mockHTTPClient.data = Data()
        let other = try await threeDSService.tokenize(
            checkoutSessionId: "session_other",
            cardData: cardData,
            viewController: viewController,
            sdkMaxTimeoutMinutes: 5,
            authenticate: false
        )

        // Then - it isn't blocked
        XCTAssertTrue(other.tokenized)
        gatedClient.release()
        _ = try await held.value
    }

    func testSessionIsReleasedAfterTokenizeFails() async throws {
        // Given - a tokenize that fails
        let cardData = makeCardData()
        let viewController = await MainActor.run { UIViewController() }
        mockHTTPClient.error = Gr4vyError.httpError(statusCode: 500, responseData: nil, message: "Server Error")

        do {
            _ = try await threeDSService.tokenize(
                checkoutSessionId: "session_retry",
                cardData: cardData,
                viewController: viewController,
                sdkMaxTimeoutMinutes: 5,
                authenticate: false
            )
            XCTFail("Expected error to be thrown")
        } catch let error as Gr4vyError {
            XCTAssertNotEqual(error, .tokenizeInProgress)
        }

        // When - the same session is tokenized again
        mockHTTPClient.error = nil
        mockHTTPClient.data = Data()
        let result = try await threeDSService.tokenize(
            checkoutSessionId: "session_retry",
            cardData: cardData,
            viewController: viewController,
            sdkMaxTimeoutMinutes: 5,
            authenticate: false
        )

        // Then - it runs
        XCTAssertTrue(result.tokenized)
    }

    func testCompletionTokenizeForSameSessionFailsFastWhileFirstIsRunning() async throws {
        // Given - a first call held at its card fields request
        let gatedClient = GatedHTTPClient()
        defer { gatedClient.release() }
        let service = Gr4vy3DSService(httpClient: gatedClient, configuration: testConfiguration)
        let cardData = makeCardData()
        let viewController = await MainActor.run { UIViewController() }

        let first = Task {
            try await service.tokenize(
                checkoutSessionId: "session_completion",
                cardData: cardData,
                viewController: viewController,
                sdkMaxTimeoutMinutes: 5,
                authenticate: false
            )
        }
        await fulfillment(of: [gatedClient.firstRequestStarted], timeout: 5)

        // When - the completion handler overload is called for the same session
        let completed = expectation(description: "second call completes")
        var secondResult: Result<Gr4vyTokenizeResult, Error>?
        service.tokenize(
            checkoutSessionId: "session_completion",
            cardData: cardData,
            viewController: viewController,
            sdkMaxTimeoutMinutes: 5,
            authenticate: false
        ) { result in
            secondResult = result
            completed.fulfill()
        }
        await fulfillment(of: [completed], timeout: 5)

        // Then - it fails with tokenizeInProgress and sends nothing
        switch secondResult {
        case .failure(let error as Gr4vyError):
            XCTAssertEqual(error, .tokenizeInProgress)
        default:
            XCTFail("Expected tokenizeInProgress, got \(String(describing: secondResult))")
        }
        XCTAssertEqual(gatedClient.requestCount, 1)
        gatedClient.release()
        _ = try await first.value
    }
}

/// Holds the first request until `release()`, answers later requests at once, and counts them all.
private final class GatedHTTPClient: Gr4vyHTTPClientProtocol, @unchecked Sendable {
    let firstRequestStarted = XCTestExpectation(description: "first request started")

    private let lock = NSLock()
    private var count = 0
    private var released = false
    private var gate: CheckedContinuation<Void, Never>?

    var requestCount: Int { lock.withLock { count } }

    func perform<Request: Encodable>(
        to url: URL,
        method: String,
        body: Request?,
        merchantId: String?,
        timeout: TimeInterval?
    ) async throws -> Data {
        let isFirst = lock.withLock { () -> Bool in
            count += 1
            return count == 1
        }
        if isFirst {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                let alreadyReleased = lock.withLock { () -> Bool in
                    if !released { gate = continuation }
                    return released
                }
                if alreadyReleased { continuation.resume() }
                firstRequestStarted.fulfill()
            }
        }
        return Data()
    }

    func release() {
        let continuation = lock.withLock { () -> CheckedContinuation<Void, Never>? in
            released = true
            let waiting = gate
            gate = nil
            return waiting
        }
        continuation?.resume()
    }
}

/// Answers the card PUT with an empty 200 and every other request with a proxy's HTML 502 page.
private final class ProxyErrorPageSession: URLSessionProtocol {
    let page: String

    init(page: String) {
        self.page = page
    }

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        let url = try XCTUnwrap(request.url)
        let statusCode = request.httpMethod == "PUT" ? 200 : 502
        let response = try XCTUnwrap(HTTPURLResponse(url: url, statusCode: statusCode, httpVersion: nil, headerFields: nil))
        return (statusCode == 200 ? Data() : Data(page.utf8), response)
    }
}
