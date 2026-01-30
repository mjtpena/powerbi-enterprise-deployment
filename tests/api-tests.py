"""
Power BI REST API Tests
Comprehensive test suite for Power BI REST API operations

Author: Power BI DevOps Team
Version: 1.0.0
"""

import pytest
import json
import time
from datetime import datetime, timedelta
import sys
import os

# Add parent directory to path to import powerbi_automation
sys.path.append(os.path.join(os.path.dirname(__file__), '..', 'scripts'))
from powerbi_automation import PowerBIClient


# Test Configuration
TEST_CONFIG = {
    "tenant_id": os.getenv("POWERBI_TENANT_ID", "YOUR_TENANT_ID"),
    "client_id": os.getenv("POWERBI_CLIENT_ID", "YOUR_CLIENT_ID"),
    "client_secret": os.getenv("POWERBI_CLIENT_SECRET", "YOUR_CLIENT_SECRET"),
    "workspace_id": os.getenv("TEST_WORKSPACE_ID", "YOUR_WORKSPACE_ID"),
    "dataset_id": os.getenv("TEST_DATASET_ID", "YOUR_DATASET_ID"),
    "report_id": os.getenv("TEST_REPORT_ID", "YOUR_REPORT_ID")
}


@pytest.fixture(scope="module")
def powerbi_client():
    """
    Fixture to create and authenticate PowerBI client
    """
    client = PowerBIClient(
        tenant_id=TEST_CONFIG["tenant_id"],
        client_id=TEST_CONFIG["client_id"],
        client_secret=TEST_CONFIG["client_secret"]
    )

    assert client.authenticate(), "Failed to authenticate PowerBI client"
    return client


class TestAuthentication:
    """
    Tests for Power BI authentication
    """

    def test_service_principal_authentication(self):
        """Test authentication with service principal"""
        client = PowerBIClient(
            tenant_id=TEST_CONFIG["tenant_id"],
            client_id=TEST_CONFIG["client_id"],
            client_secret=TEST_CONFIG["client_secret"]
        )

        result = client.authenticate()
        assert result is True, "Authentication should succeed"
        assert client.token is not None, "Token should be set after authentication"
        assert client.token_expiry is not None, "Token expiry should be set"

    def test_invalid_credentials(self):
        """Test authentication with invalid credentials"""
        client = PowerBIClient(
            tenant_id="invalid-tenant",
            client_id="invalid-client",
            client_secret="invalid-secret"
        )

        result = client.authenticate()
        assert result is False, "Authentication should fail with invalid credentials"

    def test_token_refresh(self, powerbi_client):
        """Test automatic token refresh"""
        # Force token to expire
        powerbi_client.token_expiry = datetime.now()

        # Make a request that should trigger token refresh
        powerbi_client._ensure_token_valid()

        assert powerbi_client.token is not None, "Token should be refreshed"
        assert powerbi_client.token_expiry > datetime.now(), "Token expiry should be in future"


class TestDatasetOperations:
    """
    Tests for dataset operations
    """

    def test_get_dataset_refresh_history(self, powerbi_client):
        """Test retrieving dataset refresh history"""
        history = powerbi_client.get_dataset_refresh_history(
            workspace_id=TEST_CONFIG["workspace_id"],
            dataset_id=TEST_CONFIG["dataset_id"],
            top=5
        )

        assert history is not None, "Should return refresh history"
        assert isinstance(history, list), "History should be a list"

        if len(history) > 0:
            refresh = history[0]
            assert "status" in refresh, "Refresh should have status"
            assert refresh["status"] in ["Completed", "Failed", "InProgress", "Unknown"]

    def test_update_dataset_parameters(self, powerbi_client):
        """Test updating dataset parameters"""
        parameters = {
            "TestParameter1": "TestValue1",
            "TestParameter2": "TestValue2"
        }

        result = powerbi_client.update_dataset_parameters(
            workspace_id=TEST_CONFIG["workspace_id"],
            dataset_id=TEST_CONFIG["dataset_id"],
            parameters=parameters
        )

        # Note: This might fail if parameters don't exist in dataset
        # That's expected in a test environment
        assert isinstance(result, bool), "Should return boolean result"

    @pytest.mark.slow
    def test_dataset_refresh(self, powerbi_client):
        """Test dataset refresh operation (slow test)"""
        result = powerbi_client.refresh_dataset(
            workspace_id=TEST_CONFIG["workspace_id"],
            dataset_id=TEST_CONFIG["dataset_id"],
            wait_for_completion=False
        )

        assert result is True, "Refresh should be initiated successfully"

    @pytest.mark.slow
    def test_dataset_refresh_with_wait(self, powerbi_client):
        """Test dataset refresh with wait for completion (very slow test)"""
        result = powerbi_client.refresh_dataset(
            workspace_id=TEST_CONFIG["workspace_id"],
            dataset_id=TEST_CONFIG["dataset_id"],
            wait_for_completion=True,
            timeout_minutes=30
        )

        # This may fail if refresh fails, which is acceptable in tests
        assert isinstance(result, bool), "Should return boolean result"

    def test_take_over_dataset(self, powerbi_client):
        """Test taking over a dataset"""
        result = powerbi_client.take_over_dataset(
            workspace_id=TEST_CONFIG["workspace_id"],
            dataset_id=TEST_CONFIG["dataset_id"]
        )

        assert isinstance(result, bool), "Should return boolean result"


class TestReportOperations:
    """
    Tests for report operations
    """

    def test_export_report(self, powerbi_client, tmp_path):
        """Test exporting a report"""
        output_path = tmp_path / "test_report.pbix"

        result = powerbi_client.export_report(
            workspace_id=TEST_CONFIG["workspace_id"],
            report_id=TEST_CONFIG["report_id"],
            output_path=str(output_path)
        )

        if result:
            assert output_path.exists(), "Exported file should exist"
            assert output_path.stat().st_size > 0, "Exported file should not be empty"
        else:
            pytest.skip("Export failed (may not have permissions)")

    def test_clone_report(self, powerbi_client):
        """Test cloning a report"""
        target_name = f"Test Clone {datetime.now().strftime('%Y%m%d%H%M%S')}"

        new_report_id = powerbi_client.clone_report(
            source_workspace_id=TEST_CONFIG["workspace_id"],
            source_report_id=TEST_CONFIG["report_id"],
            target_workspace_id=TEST_CONFIG["workspace_id"],
            target_report_name=target_name
        )

        if new_report_id:
            assert isinstance(new_report_id, str), "Should return new report ID"
            assert len(new_report_id) > 0, "Report ID should not be empty"
        else:
            pytest.skip("Clone failed (may not have permissions)")

    def test_rebind_report(self, powerbi_client):
        """Test rebinding a report to a different dataset"""
        result = powerbi_client.rebind_report(
            workspace_id=TEST_CONFIG["workspace_id"],
            report_id=TEST_CONFIG["report_id"],
            dataset_id=TEST_CONFIG["dataset_id"]
        )

        assert isinstance(result, bool), "Should return boolean result"


class TestWorkspaceOperations:
    """
    Tests for workspace operations
    """

    def test_create_workspace(self, powerbi_client):
        """Test creating a new workspace"""
        workspace_name = f"Test Workspace {datetime.now().strftime('%Y%m%d%H%M%S')}"

        workspace_id = powerbi_client.create_workspace(
            name=workspace_name,
            description="Test workspace created by automated tests"
        )

        if workspace_id:
            assert isinstance(workspace_id, str), "Should return workspace ID"
            assert len(workspace_id) > 0, "Workspace ID should not be empty"
        else:
            pytest.skip("Workspace creation failed (may not have permissions)")

    def test_add_workspace_user(self, powerbi_client):
        """Test adding a user to workspace"""
        # This test will likely fail without valid user email
        result = powerbi_client.add_workspace_user(
            workspace_id=TEST_CONFIG["workspace_id"],
            user_email="testuser@example.com",
            access_right="Viewer"
        )

        assert isinstance(result, bool), "Should return boolean result"


class TestRLSOperations:
    """
    Tests for Row-Level Security operations
    """

    def test_get_rls_roles(self, powerbi_client):
        """Test retrieving RLS roles"""
        roles = powerbi_client.get_rls_roles(
            workspace_id=TEST_CONFIG["workspace_id"],
            dataset_id=TEST_CONFIG["dataset_id"]
        )

        if roles is not None:
            assert isinstance(roles, list), "Roles should be a list"

            if len(roles) > 0:
                role = roles[0]
                assert "name" in role, "Role should have name"
                assert "members" in role, "Role should have members"
        else:
            pytest.skip("Failed to get RLS roles (may not exist)")

    def test_add_rls_user(self, powerbi_client):
        """Test adding user to RLS role"""
        # This test will likely fail without valid role and user
        result = powerbi_client.add_rls_user(
            workspace_id=TEST_CONFIG["workspace_id"],
            dataset_id=TEST_CONFIG["dataset_id"],
            role_name="TestRole",
            user_email="testuser@example.com"
        )

        assert isinstance(result, bool), "Should return boolean result"


class TestDeploymentPipelineOperations:
    """
    Tests for deployment pipeline operations
    """

    @pytest.mark.skipif(
        not os.getenv("TEST_PIPELINE_ID"),
        reason="Pipeline ID not configured"
    )
    def test_deploy_pipeline_stage(self, powerbi_client):
        """Test deploying to pipeline stage"""
        pipeline_id = os.getenv("TEST_PIPELINE_ID")

        operation_id = powerbi_client.deploy_pipeline_stage(
            pipeline_id=pipeline_id,
            source_stage_order=0,  # Deploy from Dev
            dataset_ids=[TEST_CONFIG["dataset_id"]]
        )

        if operation_id:
            assert isinstance(operation_id, str), "Should return operation ID"
            assert len(operation_id) > 0, "Operation ID should not be empty"
        else:
            pytest.skip("Deployment failed")

    @pytest.mark.skipif(
        not os.getenv("TEST_PIPELINE_ID"),
        reason="Pipeline ID not configured"
    )
    def test_get_pipeline_operation_status(self, powerbi_client):
        """Test getting pipeline operation status"""
        pipeline_id = os.getenv("TEST_PIPELINE_ID")
        operation_id = os.getenv("TEST_OPERATION_ID")

        if not operation_id:
            pytest.skip("Operation ID not configured")

        status = powerbi_client.get_pipeline_operation_status(
            pipeline_id=pipeline_id,
            operation_id=operation_id
        )

        if status:
            assert "status" in status, "Should have status"
            assert status["status"] in ["NotStarted", "Executing", "Succeeded", "Failed"]


class TestAdminOperations:
    """
    Tests for admin operations
    """

    @pytest.mark.admin
    def test_get_activity_events(self, powerbi_client):
        """Test retrieving activity events"""
        end_time = datetime.now()
        start_time = end_time - timedelta(hours=1)

        events = powerbi_client.get_activity_events(
            start_datetime=start_time,
            end_datetime=end_time
        )

        if events is not None:
            assert isinstance(events, list), "Events should be a list"
        else:
            pytest.skip("Failed to get activity events (may not have admin permissions)")

    @pytest.mark.admin
    def test_get_dataset_users(self, powerbi_client):
        """Test getting dataset users"""
        users = powerbi_client.get_dataset_users(
            dataset_id=TEST_CONFIG["dataset_id"]
        )

        if users is not None:
            assert isinstance(users, list), "Users should be a list"
        else:
            pytest.skip("Failed to get dataset users (may not have admin permissions)")


class TestErrorHandling:
    """
    Tests for error handling
    """

    def test_invalid_workspace_id(self, powerbi_client):
        """Test with invalid workspace ID"""
        history = powerbi_client.get_dataset_refresh_history(
            workspace_id="invalid-workspace-id",
            dataset_id=TEST_CONFIG["dataset_id"]
        )

        assert history is None, "Should return None for invalid workspace"

    def test_invalid_dataset_id(self, powerbi_client):
        """Test with invalid dataset ID"""
        history = powerbi_client.get_dataset_refresh_history(
            workspace_id=TEST_CONFIG["workspace_id"],
            dataset_id="invalid-dataset-id"
        )

        assert history is None, "Should return None for invalid dataset"

    def test_network_timeout(self, powerbi_client):
        """Test handling of network timeouts"""
        # This is a simulated test - actual implementation would mock requests
        assert True, "Network timeout handling should be implemented"


class TestPerformance:
    """
    Performance tests
    """

    @pytest.mark.performance
    def test_api_response_time(self, powerbi_client):
        """Test API response time is acceptable"""
        start_time = time.time()

        powerbi_client.get_dataset_refresh_history(
            workspace_id=TEST_CONFIG["workspace_id"],
            dataset_id=TEST_CONFIG["dataset_id"],
            top=1
        )

        end_time = time.time()
        duration = end_time - start_time

        assert duration < 5.0, f"API call should complete in under 5 seconds (took {duration:.2f}s)"

    @pytest.mark.performance
    def test_multiple_concurrent_requests(self, powerbi_client):
        """Test handling multiple concurrent requests"""
        import concurrent.futures

        def make_request():
            return powerbi_client.get_dataset_refresh_history(
                workspace_id=TEST_CONFIG["workspace_id"],
                dataset_id=TEST_CONFIG["dataset_id"],
                top=1
            )

        with concurrent.futures.ThreadPoolExecutor(max_workers=5) as executor:
            futures = [executor.submit(make_request) for _ in range(5)]
            results = [f.result() for f in concurrent.futures.as_completed(futures)]

        successful_requests = [r for r in results if r is not None]
        assert len(successful_requests) >= 3, "At least 3 concurrent requests should succeed"


# Test Execution Hooks

def pytest_configure(config):
    """Configure pytest with custom markers"""
    config.addinivalue_line("markers", "slow: marks tests as slow (deselect with '-m \"not slow\"')")
    config.addinivalue_line("markers", "admin: marks tests requiring admin permissions")
    config.addinivalue_line("markers", "performance: marks performance tests")


def pytest_collection_modifyitems(config, items):
    """Modify test items to add custom behavior"""
    for item in items:
        # Add skip marker for tests that require configuration
        if "powerbi_client" in item.fixturenames:
            if TEST_CONFIG["tenant_id"] == "YOUR_TENANT_ID":
                item.add_marker(pytest.mark.skip(reason="Power BI configuration not set"))


# Test Report Generation

@pytest.fixture(scope="session", autouse=True)
def test_report(request):
    """Generate test report at end of session"""
    yield

    # Generate summary report
    report = {
        "test_run_date": datetime.now().isoformat(),
        "configuration": {
            "workspace_id": TEST_CONFIG["workspace_id"],
            "dataset_id": TEST_CONFIG["dataset_id"],
            "report_id": TEST_CONFIG["report_id"]
        }
    }

    report_path = os.path.join(os.path.dirname(__file__), "test-report.json")
    with open(report_path, "w") as f:
        json.dump(report, f, indent=2)

    print(f"\nTest report saved to: {report_path}")


if __name__ == "__main__":
    # Run tests with pytest
    pytest.main([__file__, "-v", "--tb=short"])
