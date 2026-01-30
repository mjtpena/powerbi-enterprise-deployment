"""
Power BI Enterprise Automation - Python Implementation
This module provides automation functions for Power BI using REST API

Author: Power BI DevOps Team
Version: 1.0.0
Requires: Python 3.8+, requests, msal
"""

import json
import time
import requests
from datetime import datetime, timedelta
from typing import Dict, List, Optional, Any
import msal


class PowerBIClient:
    """
    Power BI REST API Client for enterprise automation
    """

    def __init__(self, tenant_id: str, client_id: str, client_secret: str):
        """
        Initialize Power BI client with service principal credentials

        Args:
            tenant_id: Azure AD tenant ID
            client_id: Service principal client ID
            client_secret: Service principal client secret
        """
        self.tenant_id = tenant_id
        self.client_id = client_id
        self.client_secret = client_secret
        self.base_url = "https://api.powerbi.com/v1.0/myorg"
        self.token = None
        self.token_expiry = None

    def authenticate(self) -> bool:
        """
        Authenticate to Power BI Service using service principal

        Returns:
            bool: True if authentication successful, False otherwise
        """
        try:
            authority = f"https://login.microsoftonline.com/{self.tenant_id}"
            scope = ["https://analysis.windows.net/powerbi/api/.default"]

            app = msal.ConfidentialClientApplication(
                self.client_id,
                authority=authority,
                client_credential=self.client_secret
            )

            result = app.acquire_token_for_client(scopes=scope)

            if "access_token" in result:
                self.token = result["access_token"]
                self.token_expiry = datetime.now() + timedelta(seconds=result.get("expires_in", 3600))
                print("Successfully authenticated to Power BI Service")
                return True
            else:
                print(f"Authentication failed: {result.get('error_description', 'Unknown error')}")
                return False

        except Exception as e:
            print(f"Failed to authenticate: {str(e)}")
            return False

    def _ensure_token_valid(self):
        """Ensure access token is valid, refresh if needed"""
        if not self.token or datetime.now() >= self.token_expiry:
            self.authenticate()

    def _get_headers(self) -> Dict[str, str]:
        """Get HTTP headers with authorization token"""
        self._ensure_token_valid()
        return {
            "Authorization": f"Bearer {self.token}",
            "Content-Type": "application/json"
        }

    def _make_request(self, method: str, endpoint: str, data: Optional[Dict] = None) -> Optional[Any]:
        """
        Make HTTP request to Power BI REST API

        Args:
            method: HTTP method (GET, POST, PUT, DELETE)
            endpoint: API endpoint
            data: Request body data

        Returns:
            Response data or None if error
        """
        try:
            url = f"{self.base_url}/{endpoint}"
            headers = self._get_headers()

            if method.upper() == "GET":
                response = requests.get(url, headers=headers)
            elif method.upper() == "POST":
                response = requests.post(url, headers=headers, json=data)
            elif method.upper() == "PUT":
                response = requests.put(url, headers=headers, json=data)
            elif method.upper() == "DELETE":
                response = requests.delete(url, headers=headers)
            else:
                raise ValueError(f"Unsupported HTTP method: {method}")

            response.raise_for_status()

            if response.content:
                return response.json()
            return True

        except requests.exceptions.RequestException as e:
            print(f"API request failed: {str(e)}")
            if hasattr(e, 'response') and e.response is not None:
                print(f"Response: {e.response.text}")
            return None

    # Dataset Operations

    def refresh_dataset(self, workspace_id: str, dataset_id: str,
                       wait_for_completion: bool = False,
                       timeout_minutes: int = 60) -> bool:
        """
        Refresh a Power BI dataset

        Args:
            workspace_id: Workspace ID
            dataset_id: Dataset ID
            wait_for_completion: Wait for refresh to complete
            timeout_minutes: Timeout in minutes

        Returns:
            bool: True if successful, False otherwise
        """
        try:
            print(f"Starting refresh for dataset {dataset_id} in workspace {workspace_id}")

            endpoint = f"groups/{workspace_id}/datasets/{dataset_id}/refreshes"
            result = self._make_request("POST", endpoint, {"notifyOption": "MailOnFailure"})

            if not result:
                return False

            if wait_for_completion:
                print(f"Waiting for refresh to complete (timeout: {timeout_minutes} minutes)...")
                timeout = datetime.now() + timedelta(minutes=timeout_minutes)
                completed = False

                while datetime.now() < timeout and not completed:
                    time.sleep(30)

                    refresh_history = self.get_dataset_refresh_history(
                        workspace_id, dataset_id, top=1
                    )

                    if refresh_history and len(refresh_history) > 0:
                        status = refresh_history[0]["status"]
                        print(f"Current status: {status}")

                        if status == "Completed":
                            completed = True
                            print("Dataset refresh completed successfully")
                        elif status == "Failed":
                            error = refresh_history[0].get("serviceExceptionJson", "Unknown error")
                            print(f"Dataset refresh failed: {error}")
                            return False

                if not completed:
                    print(f"Dataset refresh timed out after {timeout_minutes} minutes")
                    return False
            else:
                print("Dataset refresh initiated successfully")

            return True

        except Exception as e:
            print(f"Failed to refresh dataset: {str(e)}")
            return False

    def get_dataset_refresh_history(self, workspace_id: str, dataset_id: str,
                                   top: int = 10) -> Optional[List[Dict]]:
        """
        Get dataset refresh history

        Args:
            workspace_id: Workspace ID
            dataset_id: Dataset ID
            top: Number of refresh records to return

        Returns:
            List of refresh records or None if error
        """
        try:
            endpoint = f"groups/{workspace_id}/datasets/{dataset_id}/refreshes?$top={top}"
            result = self._make_request("GET", endpoint)

            if result and "value" in result:
                return result["value"]
            return None

        except Exception as e:
            print(f"Failed to get refresh history: {str(e)}")
            return None

    def update_dataset_parameters(self, workspace_id: str, dataset_id: str,
                                 parameters: Dict[str, str]) -> bool:
        """
        Update dataset parameters

        Args:
            workspace_id: Workspace ID
            dataset_id: Dataset ID
            parameters: Dictionary of parameter names and values

        Returns:
            bool: True if successful, False otherwise
        """
        try:
            update_details = [
                {"name": name, "newValue": value}
                for name, value in parameters.items()
            ]

            endpoint = f"groups/{workspace_id}/datasets/{dataset_id}/Default.UpdateParameters"
            result = self._make_request("POST", endpoint, {"updateDetails": update_details})

            if result:
                print("Dataset parameters updated successfully")
                return True
            return False

        except Exception as e:
            print(f"Failed to update dataset parameters: {str(e)}")
            return False

    def take_over_dataset(self, workspace_id: str, dataset_id: str) -> bool:
        """
        Take over a dataset

        Args:
            workspace_id: Workspace ID
            dataset_id: Dataset ID

        Returns:
            bool: True if successful, False otherwise
        """
        try:
            endpoint = f"groups/{workspace_id}/datasets/{dataset_id}/Default.TakeOver"
            result = self._make_request("POST", endpoint)

            if result:
                print(f"Successfully took over dataset {dataset_id}")
                return True
            return False

        except Exception as e:
            print(f"Failed to take over dataset: {str(e)}")
            return False

    # Report Operations

    def export_report(self, workspace_id: str, report_id: str, output_path: str) -> bool:
        """
        Export Power BI report

        Args:
            workspace_id: Workspace ID
            report_id: Report ID
            output_path: Output file path

        Returns:
            bool: True if successful, False otherwise
        """
        try:
            endpoint = f"groups/{workspace_id}/reports/{report_id}/Export"
            url = f"{self.base_url}/{endpoint}"
            headers = self._get_headers()

            response = requests.get(url, headers=headers)
            response.raise_for_status()

            with open(output_path, 'wb') as f:
                f.write(response.content)

            print(f"Report exported successfully to {output_path}")
            return True

        except Exception as e:
            print(f"Failed to export report: {str(e)}")
            return False

    def clone_report(self, source_workspace_id: str, source_report_id: str,
                    target_workspace_id: str, target_report_name: str,
                    target_dataset_id: Optional[str] = None) -> Optional[str]:
        """
        Clone a Power BI report

        Args:
            source_workspace_id: Source workspace ID
            source_report_id: Source report ID
            target_workspace_id: Target workspace ID
            target_report_name: Name for the cloned report
            target_dataset_id: Optional target dataset ID

        Returns:
            New report ID or None if error
        """
        try:
            body = {
                "name": target_report_name,
                "targetWorkspaceId": target_workspace_id
            }

            if target_dataset_id:
                body["targetModelId"] = target_dataset_id

            endpoint = f"groups/{source_workspace_id}/reports/{source_report_id}/Clone"
            result = self._make_request("POST", endpoint, body)

            if result and "id" in result:
                print(f"Report cloned successfully. New report ID: {result['id']}")
                return result["id"]
            return None

        except Exception as e:
            print(f"Failed to clone report: {str(e)}")
            return None

    def rebind_report(self, workspace_id: str, report_id: str, dataset_id: str) -> bool:
        """
        Rebind report to different dataset

        Args:
            workspace_id: Workspace ID
            report_id: Report ID
            dataset_id: New dataset ID

        Returns:
            bool: True if successful, False otherwise
        """
        try:
            endpoint = f"groups/{workspace_id}/reports/{report_id}/Rebind"
            result = self._make_request("POST", endpoint, {"datasetId": dataset_id})

            if result:
                print(f"Report rebound to dataset {dataset_id} successfully")
                return True
            return False

        except Exception as e:
            print(f"Failed to rebind report: {str(e)}")
            return False

    # Workspace Operations

    def create_workspace(self, name: str, description: Optional[str] = None) -> Optional[str]:
        """
        Create a new Power BI workspace

        Args:
            name: Workspace name
            description: Workspace description

        Returns:
            Workspace ID or None if error
        """
        try:
            body = {"name": name}
            if description:
                body["description"] = description

            endpoint = "groups?workspaceV2=True"
            result = self._make_request("POST", endpoint, body)

            if result and "id" in result:
                print(f"Workspace created successfully. Workspace ID: {result['id']}")
                return result["id"]
            return None

        except Exception as e:
            print(f"Failed to create workspace: {str(e)}")
            return None

    def add_workspace_user(self, workspace_id: str, user_email: str,
                          access_right: str = "Member") -> bool:
        """
        Add user to workspace

        Args:
            workspace_id: Workspace ID
            user_email: User email address
            access_right: Access level (Admin, Member, Contributor, Viewer)

        Returns:
            bool: True if successful, False otherwise
        """
        try:
            body = {
                "identifier": user_email,
                "groupUserAccessRight": access_right,
                "principalType": "User"
            }

            endpoint = f"groups/{workspace_id}/users"
            result = self._make_request("POST", endpoint, body)

            if result:
                print(f"User {user_email} added to workspace with {access_right} access")
                return True
            return False

        except Exception as e:
            print(f"Failed to add user to workspace: {str(e)}")
            return False

    # RLS Operations

    def add_rls_user(self, workspace_id: str, dataset_id: str,
                    role_name: str, user_email: str) -> bool:
        """
        Add user to RLS role

        Args:
            workspace_id: Workspace ID
            dataset_id: Dataset ID
            role_name: RLS role name
            user_email: User email address

        Returns:
            bool: True if successful, False otherwise
        """
        try:
            body = {
                "identifier": user_email,
                "principalType": "User"
            }

            endpoint = f"groups/{workspace_id}/datasets/{dataset_id}/roles/{role_name}/users"
            result = self._make_request("POST", endpoint, body)

            if result:
                print(f"User {user_email} added to RLS role {role_name}")
                return True
            return False

        except Exception as e:
            print(f"Failed to add user to RLS role: {str(e)}")
            return False

    def get_rls_roles(self, workspace_id: str, dataset_id: str) -> Optional[List[Dict]]:
        """
        Get RLS roles for a dataset

        Args:
            workspace_id: Workspace ID
            dataset_id: Dataset ID

        Returns:
            List of roles or None if error
        """
        try:
            endpoint = f"groups/{workspace_id}/datasets/{dataset_id}/roles"
            result = self._make_request("GET", endpoint)

            if result and "value" in result:
                roles = []
                for role in result["value"]:
                    # Get members for each role
                    members_endpoint = f"groups/{workspace_id}/datasets/{dataset_id}/roles/{role['name']}/users"
                    members_result = self._make_request("GET", members_endpoint)

                    roles.append({
                        "name": role["name"],
                        "members": members_result.get("value", []) if members_result else []
                    })
                return roles
            return None

        except Exception as e:
            print(f"Failed to get RLS roles: {str(e)}")
            return None

    # Deployment Pipeline Operations

    def deploy_pipeline_stage(self, pipeline_id: str, source_stage_order: int,
                             dataset_ids: Optional[List[str]] = None,
                             report_ids: Optional[List[str]] = None) -> Optional[str]:
        """
        Deploy to deployment pipeline stage

        Args:
            pipeline_id: Pipeline ID
            source_stage_order: Source stage (0=Dev, 1=Test, 2=Prod)
            dataset_ids: List of dataset IDs to deploy
            report_ids: List of report IDs to deploy

        Returns:
            Operation ID or None if error
        """
        try:
            body = {"sourceStageOrder": source_stage_order}

            if dataset_ids:
                body["datasets"] = [{"sourceId": ds_id} for ds_id in dataset_ids]

            if report_ids:
                body["reports"] = [{"sourceId": rpt_id} for rpt_id in report_ids]

            endpoint = f"pipelines/{pipeline_id}/Deploy"
            result = self._make_request("POST", endpoint, body)

            if result and "id" in result:
                print(f"Deployment initiated successfully. Operation ID: {result['id']}")
                return result["id"]
            return None

        except Exception as e:
            print(f"Failed to deploy: {str(e)}")
            return None

    def get_pipeline_operation_status(self, pipeline_id: str,
                                     operation_id: str) -> Optional[Dict]:
        """
        Get deployment pipeline operation status

        Args:
            pipeline_id: Pipeline ID
            operation_id: Operation ID

        Returns:
            Operation status dict or None if error
        """
        try:
            endpoint = f"pipelines/{pipeline_id}/Operations/{operation_id}"
            result = self._make_request("GET", endpoint)

            if result:
                return {
                    "status": result.get("status"),
                    "startTime": result.get("startTime"),
                    "endTime": result.get("endTime"),
                    "percentComplete": result.get("percentComplete")
                }
            return None

        except Exception as e:
            print(f"Failed to get operation status: {str(e)}")
            return None

    # Monitoring and Admin Operations

    def get_activity_events(self, start_datetime: datetime,
                           end_datetime: datetime) -> Optional[List[Dict]]:
        """
        Get Power BI activity events

        Args:
            start_datetime: Start date/time
            end_datetime: End date/time

        Returns:
            List of activity events or None if error
        """
        try:
            start = start_datetime.strftime("%Y-%m-%dT%H:%M:%S")
            end = end_datetime.strftime("%Y-%m-%dT%H:%M:%S")

            endpoint = f"admin/activityevents?startDateTime='{start}'&endDateTime='{end}'"
            result = self._make_request("GET", endpoint)

            if result and "activityEventEntities" in result:
                return result["activityEventEntities"]
            return None

        except Exception as e:
            print(f"Failed to get activity events: {str(e)}")
            return None

    def get_dataset_users(self, dataset_id: str) -> Optional[List[Dict]]:
        """
        Get dataset usage information

        Args:
            dataset_id: Dataset ID

        Returns:
            List of users or None if error
        """
        try:
            endpoint = f"admin/datasets/{dataset_id}/users"
            result = self._make_request("GET", endpoint)

            if result and "value" in result:
                return result["value"]
            return None

        except Exception as e:
            print(f"Failed to get dataset users: {str(e)}")
            return None


def main():
    """
    Example usage of PowerBIClient
    """
    # Initialize client
    client = PowerBIClient(
        tenant_id="YOUR_TENANT_ID",
        client_id="YOUR_CLIENT_ID",
        client_secret="YOUR_CLIENT_SECRET"
    )

    # Authenticate
    if not client.authenticate():
        print("Authentication failed")
        return

    # Example operations
    workspace_id = "YOUR_WORKSPACE_ID"
    dataset_id = "YOUR_DATASET_ID"

    # Refresh dataset
    client.refresh_dataset(workspace_id, dataset_id, wait_for_completion=True)

    # Get refresh history
    history = client.get_dataset_refresh_history(workspace_id, dataset_id, top=5)
    print(f"Recent refreshes: {json.dumps(history, indent=2)}")

    # Update dataset parameters
    parameters = {
        "ServerName": "newserver.database.windows.net",
        "DatabaseName": "NewDatabase"
    }
    client.update_dataset_parameters(workspace_id, dataset_id, parameters)


if __name__ == "__main__":
    main()
